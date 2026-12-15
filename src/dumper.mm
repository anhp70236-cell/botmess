#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>
#include <unordered_set>
#include <vector>

extern "C" kern_return_t mach_vm_read_overwrite(
    vm_map_t target_task,
    mach_vm_address_t address,
    mach_vm_size_t size,
    mach_vm_address_t data,
    mach_vm_size_t *outsize);

// ============================================================================
// Safe Memory Reading (Prevents EXC_BAD_ACCESS / crashes on any pointer)
// ============================================================================

static bool safe_read(uintptr_t addr, void *out, size_t size) {
    if (addr < 0x10000ULL) return false;
    mach_vm_size_t out_size = 0;
    kern_return_t kr = mach_vm_read_overwrite(
        mach_task_self(),
        (mach_vm_address_t)addr,
        (mach_vm_size_t)size,
        (mach_vm_address_t)out,
        &out_size);
    return kr == KERN_SUCCESS && out_size == size;
}

template <typename T>
static bool safe_read_val(uintptr_t addr, T &out) {
    return safe_read(addr, &out, sizeof(T));
}

static uintptr_t untag_ptr(uintptr_t p) {
    return p & 0x007FFFFFFFFFFFFFULL;
}

static bool safe_read_cstr(uintptr_t addr, char *buf, size_t max_len) {
    if (max_len == 0) return false;
    buf[0] = '\0';
    uintptr_t clean = untag_ptr(addr);
    if (clean < 0x10000ULL) return false;

    size_t pos = 0;
    while (pos < max_len - 1) {
        size_t chunk = 64;
        if (pos + chunk > max_len - 1) chunk = max_len - 1 - pos;
        char tmp[64];
        mach_vm_size_t out_sz = 0;
        kern_return_t kr = mach_vm_read_overwrite(
            mach_task_self(),
            (mach_vm_address_t)(clean + pos),
            (mach_vm_size_t)chunk,
            (mach_vm_address_t)tmp,
            &out_sz);
        if (kr != KERN_SUCCESS || out_sz == 0) {
            for (size_t i = 0; i < chunk; i++) {
                char c = 0;
                if (!safe_read(clean + pos + i, &c, 1)) {
                    buf[pos] = '\0';
                    return pos > 0;
                }
                if (c == '\0') {
                    buf[pos] = '\0';
                    return true;
                }
                if ((unsigned char)c < 0x20 && c != '\t') {
                    buf[0] = '\0';
                    return false;
                }
                buf[pos++] = c;
            }
            break;
        }
        for (size_t i = 0; i < (size_t)out_sz; i++) {
            char c = tmp[i];
            if (c == '\0') {
                buf[pos] = '\0';
                return true;
            }
            if ((unsigned char)c < 0x20 && c != '\t') {
                buf[0] = '\0';
                return false;
            }
            buf[pos++] = c;
        }
    }
    buf[pos] = '\0';
    return pos > 0;
}

// ============================================================================
// Minimal Pure-C ZIP Writer (Deflate via zlib, supports large dump.cs)
// ============================================================================

struct ZipEntry {
    char *name;
    uint32_t crc32;
    uint32_t comp_size;
    uint32_t uncomp_size;
    uint32_t local_header_offset;
    uint16_t method;
};

static void write_u16(FILE *f, uint16_t v) {
    uint8_t b[2] = {(uint8_t)(v & 0xFF), (uint8_t)((v >> 8) & 0xFF)};
    fwrite(b, 1, 2, f);
}

static void write_u32(FILE *f, uint32_t v) {
    uint8_t b[4] = {
        (uint8_t)(v & 0xFF),
        (uint8_t)((v >> 8) & 0xFF),
        (uint8_t)((v >> 16) & 0xFF),
        (uint8_t)((v >> 24) & 0xFF)};
    fwrite(b, 1, 4, f);
}

static bool create_zip_from_files(const char *zip_path, const char **file_paths, const char **entry_names, int count) {
    FILE *zf = fopen(zip_path, "wb");
    if (!zf) return false;

    ZipEntry *entries = (ZipEntry *)calloc(count, sizeof(ZipEntry));
    for (int i = 0; i < count; i++) {
        FILE *sf = fopen(file_paths[i], "rb");
        if (!sf) continue;

        uint32_t local_off = (uint32_t)ftell(zf);
        uint16_t name_len = (uint16_t)strlen(entry_names[i]);
        entries[i].name = strdup(entry_names[i]);
        entries[i].local_header_offset = local_off;
        entries[i].method = 8; // Deflate

        write_u32(zf, 0x04034b50);
        write_u16(zf, 20);
        write_u16(zf, 0);
        write_u16(zf, 8);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, 0);
        write_u16(zf, name_len);
        write_u16(zf, 0);
        fwrite(entry_names[i], 1, name_len, zf);

        z_stream zs;
        memset(&zs, 0, sizeof(zs));
        deflateInit2(&zs, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -MAX_WBITS, 8, Z_DEFAULT_STRATEGY);

        uint8_t in_buf[32768];
        uint8_t out_buf[32768];
        uint32_t crc = (uint32_t)crc32(0L, Z_NULL, 0);
        uint32_t uncomp_total = 0;
        uint32_t comp_total = 0;

        while (true) {
            size_t n = fread(in_buf, 1, sizeof(in_buf), sf);
            if (n > 0) {
                crc = (uint32_t)crc32(crc, in_buf, (uInt)n);
                uncomp_total += (uint32_t)n;
            }
            int flush = feof(sf) ? Z_FINISH : Z_NO_FLUSH;
            zs.avail_in = (uInt)n;
            zs.next_in = in_buf;
            do {
                zs.avail_out = sizeof(out_buf);
                zs.next_out = out_buf;
                deflate(&zs, flush);
                size_t have = sizeof(out_buf) - zs.avail_out;
                if (have > 0) {
                    fwrite(out_buf, 1, have, zf);
                    comp_total += (uint32_t)have;
                }
            } while (zs.avail_out == 0);
            if (flush == Z_FINISH) break;
        }

        deflateEnd(&zs);
        fclose(sf);

        entries[i].crc32 = crc;
        entries[i].comp_size = comp_total;
        entries[i].uncomp_size = uncomp_total;

        long cur_end = ftell(zf);
        fseek(zf, local_off + 14, SEEK_SET);
        write_u32(zf, crc);
        write_u32(zf, comp_total);
        write_u32(zf, uncomp_total);
        fseek(zf, cur_end, SEEK_SET);
    }

    uint32_t cd_offset = (uint32_t)ftell(zf);
    uint16_t valid_count = 0;
    for (int i = 0; i < count; i++) {
        if (!entries[i].name) continue;
        valid_count++;
        uint16_t name_len = (uint16_t)strlen(entries[i].name);
        write_u32(zf, 0x02014b50);
        write_u16(zf, 20);
        write_u16(zf, 20);
        write_u16(zf, 0);
        write_u16(zf, entries[i].method);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, entries[i].crc32);
        write_u32(zf, entries[i].comp_size);
        write_u32(zf, entries[i].uncomp_size);
        write_u16(zf, name_len);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u16(zf, 0);
        write_u32(zf, 0);
        write_u32(zf, entries[i].local_header_offset);
        fwrite(entries[i].name, 1, name_len, zf);
        free(entries[i].name);
    }
    uint32_t cd_size = (uint32_t)ftell(zf) - cd_offset;

    write_u32(zf, 0x06054b50);
    write_u16(zf, 0);
    write_u16(zf, 0);
    write_u16(zf, valid_count);
    write_u16(zf, valid_count);
    write_u32(zf, cd_size);
    write_u32(zf, cd_offset);
    write_u16(zf, 0);

    free(entries);
    fclose(zf);
    return valid_count > 0;
}

// ============================================================================
// Mach-O Image Helpers
// ============================================================================

struct ImageRange {
    uintptr_t base;
    uintptr_t text_start;
    uintptr_t text_end;
    intptr_t slide;
    char name[256];
};

static bool find_unity_image(ImageRange &out) {
    memset(&out, 0, sizeof(out));
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        if (strstr(name, "UnityFramework") || strstr(name, "libil2cpp")) {
            const struct mach_header_64 *hdr = (const struct mach_header_64 *)_dyld_get_image_header(i);
            if (!hdr || hdr->magic != MH_MAGIC_64) continue;
            out.base = (uintptr_t)hdr;
            out.slide = _dyld_get_image_vmaddr_slide(i);
            strncpy(out.name, name, sizeof(out.name) - 1);

            const uint8_t *cmd_ptr = (const uint8_t *)(hdr + 1);
            for (uint32_t c = 0; c < hdr->ncmds; c++) {
                const struct load_command *lc = (const struct load_command *)cmd_ptr;
                if (lc->cmd == LC_SEGMENT_64) {
                    const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
                    if (strcmp(seg->segname, "__TEXT") == 0) {
                        const struct section_64 *sect = (const struct section_64 *)(seg + 1);
                        for (uint32_t s = 0; s < seg->nsects; s++) {
                            if (strcmp(sect[s].sectname, "__text") == 0) {
                                out.text_start = (uintptr_t)(sect[s].addr + out.slide);
                                out.text_end = out.text_start + (uintptr_t)sect[s].size;
                                break;
                            }
                        }
                        if (out.text_start == 0) {
                            out.text_start = out.base;
                            out.text_end = out.base + (uintptr_t)seg->vmsize;
                        }
                        break;
                    }
                }
                cmd_ptr += lc->cmdsize;
            }
            return true;
        }
    }
    return false;
}

// ============================================================================
// Standard IL2CPP API Function Pointers
// ============================================================================

typedef void *(*fn_domain_get)(void);
typedef void **(*fn_domain_get_assemblies)(void *domain, size_t *size);
typedef void *(*fn_assembly_get_image)(void *assembly);
typedef size_t (*fn_image_get_class_count)(void *image);
typedef void *(*fn_image_get_class)(void *image, size_t index);
typedef const char *(*fn_class_get_name)(void *klass);
typedef const char *(*fn_class_get_namespace)(void *klass);
typedef void *(*fn_class_get_methods)(void *klass, void **iter);
typedef void *(*fn_class_get_fields)(void *klass, void **iter);
typedef const char *(*fn_field_get_name)(void *field);
typedef size_t (*fn_field_get_offset)(void *field);
typedef void *(*fn_field_get_type)(void *field);
typedef const char *(*fn_method_get_name)(void *method);
typedef uint32_t (*fn_method_get_param_count)(void *method);
typedef void *(*fn_method_get_param)(void *method, uint32_t index);
typedef void *(*fn_method_get_return_type)(void *method);
typedef char *(*fn_type_get_name)(void *type);
typedef void (*fn_free)(void *ptr);

// Petit Planet (MHY01) Internal VM Pointers
typedef void *(*fn_mhy_get_type_def)(uint32_t index);
typedef void *(*fn_mhy_get_methods)(void *klass, void **iter);
typedef void *(*fn_mhy_get_fields)(void *klass, void **iter);
typedef uintptr_t (*fn_mhy_method_get_name)(void *method);

// ============================================================================
// JSON Escaping Helper
// ============================================================================

static void write_json_escaped(FILE *f, const char *s) {
    fputc('"', f);
    if (s) {
        for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
            unsigned char c = *p;
            if (c == '"') fputs("\\\"", f);
            else if (c == '\\') fputs("\\\\", f);
            else if (c == '\n') fputs("\\n", f);
            else if (c == '\r') fputs("\\r", f);
            else if (c == '\t') fputs("\\t", f);
            else if (c >= 0x20 && c < 0x7F) fputc(c, f);
            else fprintf(f, "\\u%04x", c);
        }
    }
    fputc('"', f);
}

// ============================================================================
// Dumper State & UI Callback
// ============================================================================

static void (^g_status_callback)(NSString *status, BOOL done, NSString *zipPath) = nil;
static volatile bool g_is_dumping = false;

static void update_status(NSString *msg, BOOL done, NSString *zipPath) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (g_status_callback) {
            g_status_callback(msg, done, zipPath);
        }
    });
}

// ============================================================================
// Petit Planet (MHY01) Safe Self-Calibrating Dumper
// ============================================================================

static bool safe_get_method_name(uintptr_t method_addr, fn_mhy_method_get_name method_get_name, char *out, size_t out_sz) {
    // First try cached name at *(method + 0x38) + 0x10 without calling into VM
    uintptr_t cache_ptr = 0;
    if (safe_read_val(method_addr + 0x38, cache_ptr) && cache_ptr > 0x10000ULL) {
        uintptr_t name_ptr = 0;
        if (safe_read_val(cache_ptr + 0x10, name_ptr) && name_ptr > 0x10000ULL) {
            if (safe_read_cstr(name_ptr, out, out_sz)) return true;
        }
    }
    // Verify method->klass (+0x10) and methodMetadataHandle (+0x18) before calling Method::GetName
    uintptr_t m_klass = 0, m_meta = 0;
    if (safe_read_val(method_addr + 0x10, m_klass) && m_klass > 0x10000ULL &&
        safe_read_val(method_addr + 0x18, m_meta) && m_meta > 0x10000ULL) {
        uintptr_t raw = method_get_name((void *)method_addr);
        if (safe_read_cstr(raw, out, out_sz)) return true;
    }
    return false;
}

static bool dump_petit_planet(const ImageRange &img, FILE *cs_file, FILE *json_file, FILE *sum_file,
                              uint64_t &out_classes, uint64_t &out_methods, uint64_t &out_fields) {
    // Verified RVAs for com.HoYoverse.Planet v1.0.0 UnityFramework:
    const uintptr_t RVA_TYPEDEF_TABLE   = 0x1671C1D8ULL; // s_TypeInfoTable (0xED28 = 60,712 TypeDefinitions)
    const uintptr_t RVA_TYPE_TABLE      = 0x1671C1B8ULL; // s_TypeInfoDefinitionTable (0x810F6 = 528,630 entries)
    const uintptr_t RVA_GET_TYPE_DEF    = 0x112D5EF0ULL; // GetTypeInfoFromTypeDefinitionIndex(uint32_t)
    const uintptr_t RVA_GET_FIELDS      = 0x113744A8ULL; // Class::GetFields(klass, &iter)
    const uintptr_t RVA_GET_METHODS     = 0x113749E8ULL; // Class::GetMethods(klass, &iter)
    const uintptr_t RVA_METHOD_GET_NAME = 0x1139632CULL; // Method::GetName(method)
    const uint32_t TOTAL_TYPEDEFS       = 0xED28U;       // 60,712
    const uint32_t TOTAL_TYPES          = 0x810F6U;      // 528,630

    fn_mhy_get_type_def get_type_def = (fn_mhy_get_type_def)(img.base + RVA_GET_TYPE_DEF);
    fn_mhy_get_fields get_fields = (fn_mhy_get_fields)(img.base + RVA_GET_FIELDS);
    fn_mhy_get_methods get_methods = (fn_mhy_get_methods)(img.base + RVA_GET_METHODS);
    fn_mhy_method_get_name method_get_name = (fn_mhy_method_get_name)(img.base + RVA_METHOD_GET_NAME);

    uintptr_t typedef_table_ptr = 0;
    uintptr_t type_table_ptr = 0;
    if (!safe_read_val(img.base + RVA_TYPEDEF_TABLE, typedef_table_ptr) || typedef_table_ptr < 0x10000ULL) {
        update_status(@"Lỗi: s_TypeInfoTable chưa khởi tạo. Hãy vào game rồi bấm /start lại.", YES, nil);
        return false;
    }
    safe_read_val(img.base + RVA_TYPE_TABLE, type_table_ptr);

    // Step 1: Auto-calibrate Il2CppClass (name, namespaze) & MethodInfo (methodPointer) offsets
    int off_klass_name = -1;
    int off_klass_ns = -1;
    int off_method_ptr = -1;
    void *system_object_klass = NULL;

    char buf1[256];
    for (uint32_t i = 0; i < 500 && off_klass_name < 0; i++) {
        uintptr_t klass_addr = 0;
        if (!safe_read_val(typedef_table_ptr + (uintptr_t)i * 8, klass_addr) || klass_addr == 0) {
            klass_addr = (uintptr_t)get_type_def(i);
        }
        if (klass_addr < 0x10000ULL) continue;

        int found_sys = -1, found_obj = -1;
        for (int off = 0; off < 0x120; off += 8) {
            uintptr_t p = 0;
            if (!safe_read_val(klass_addr + off, p)) continue;
            if (safe_read_cstr(p, buf1, sizeof(buf1))) {
                if (strcmp(buf1, "System") == 0) found_sys = off;
                else if (strcmp(buf1, "Object") == 0) found_obj = off;
            }
        }
        if (found_sys >= 0 && found_obj >= 0) {
            off_klass_ns = found_sys;
            off_klass_name = found_obj;
            system_object_klass = (void *)klass_addr;
        }
    }

    if (off_klass_name < 0 || off_klass_ns < 0) {
        update_status(@"Lỗi calibrate Il2CppClass offsets (không tìm thấy System.Object).", YES, nil);
        return false;
    }

    // Calibrate MethodInfo::methodPointer using System.Object methods
    if (system_object_klass) {
        uint16_t mc = 0;
        if (safe_read_val((uintptr_t)system_object_klass + 0x16, mc) && mc > 0) {
            void *iter = NULL;
            void *m = get_methods(system_object_klass, &iter);
            while (m) {
                for (int off = 0; off < 0x48; off += 8) {
                    uintptr_t p = 0;
                    if (safe_read_val((uintptr_t)m + off, p)) {
                        if (p >= img.text_start && p < img.text_end) {
                            off_method_ptr = off;
                            break;
                        }
                    }
                }
                if (off_method_ptr >= 0) break;
                m = get_methods(system_object_klass, &iter);
            }
        }
    }
    if (off_method_ptr < 0) off_method_ptr = 0;

    fprintf(sum_file, "Mode: Petit Planet (MHY01 Stripped IL2CPP)\n");
    fprintf(sum_file, "Image: %s\n", img.name);
    fprintf(sum_file, "Base: 0x%llX | Slide: 0x%llX\n", (unsigned long long)img.base, (unsigned long long)img.slide);
    fprintf(sum_file, "Text: 0x%llX - 0x%llX\n", (unsigned long long)img.text_start, (unsigned long long)img.text_end);
    fprintf(sum_file, "Calibrated: Class::name=+0x%X, Class::namespaze=+0x%X, Method::ptr=+0x%X\n",
            off_klass_name, off_klass_ns, off_method_ptr);

    // Collect all unique Il2CppClass* pointers:
    // 1) All 60,712 TypeDefinitions via s_TypeInfoTable + GetTypeInfoFromTypeDefinitionIndex
    // 2) All already-populated entries in s_TypeInfoDefinitionTable (read-only)
    // 3) Any nestedTypes recursively
    std::unordered_set<uintptr_t> seen;
    std::vector<uintptr_t> queue;
    seen.reserve(80000);
    queue.reserve(80000);

    for (uint32_t i = 0; i < TOTAL_TYPEDEFS; i++) {
        if ((i % 2000) == 0) {
            update_status([NSString stringWithFormat:@"Bước 1/2: Nạp classes %u / %u...", i, TOTAL_TYPEDEFS], NO, nil);
        }
        uintptr_t klass_addr = 0;
        if (!safe_read_val(typedef_table_ptr + (uintptr_t)i * 8, klass_addr) || klass_addr == 0) {
            klass_addr = (uintptr_t)get_type_def(i);
        }
        if (klass_addr >= 0x10000ULL && seen.insert(klass_addr).second) {
            queue.push_back(klass_addr);
        }
    }

    if (type_table_ptr >= 0x10000ULL) {
        for (uint32_t i = 0; i < TOTAL_TYPES; i++) {
            uintptr_t klass_addr = 0;
            if (safe_read_val(type_table_ptr + (uintptr_t)i * 8, klass_addr) && klass_addr >= 0x10000ULL) {
                if (seen.insert(klass_addr).second) {
                    queue.push_back(klass_addr);
                }
            }
        }
    }

    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    char cname[256], cns[256], pname[256], mname[256], fname[256];
    for (size_t idx = 0; idx < queue.size(); idx++) {
        if ((idx % 2000) == 0) {
            update_status([NSString stringWithFormat:@"Bước 2/2: Dump %zu / %zu classes...", idx, queue.size()], NO, nil);
        }

        uintptr_t klass_addr = queue[idx];

        // Enqueue any already-populated nestedTypes (+0x78, count +0x120)
        uint16_t nested_count = 0;
        uintptr_t nested_ptr = 0;
        if (safe_read_val(klass_addr + 0x120, nested_count) && nested_count > 0 && nested_count < 4096 &&
            safe_read_val(klass_addr + 0x78, nested_ptr) && nested_ptr >= 0x10000ULL) {
            for (uint16_t n = 0; n < nested_count; n++) {
                uintptr_t nk = 0;
                if (safe_read_val(nested_ptr + (uintptr_t)n * 8, nk) && nk >= 0x10000ULL) {
                    if (seen.insert(nk).second) {
                        queue.push_back(nk);
                    }
                }
            }
        }

        uintptr_t p_name = 0, p_ns = 0, p_parent = 0;
        safe_read_val(klass_addr + off_klass_name, p_name);
        safe_read_val(klass_addr + off_klass_ns, p_ns);
        safe_read_val(klass_addr + 0xE0, p_parent);

        if (!safe_read_cstr(p_name, cname, sizeof(cname))) strcpy(cname, "<Unknown>");
        if (!safe_read_cstr(p_ns, cns, sizeof(cns))) cns[0] = '\0';

        pname[0] = '\0';
        if (p_parent >= 0x10000ULL) {
            uintptr_t pp_name = 0;
            if (safe_read_val(p_parent + off_klass_name, pp_name)) {
                safe_read_cstr(pp_name, pname, sizeof(pname));
            }
        }

        out_classes++;

        if (pname[0]) {
            fprintf(cs_file, "\n// Namespace: %s\nclass %s : %s\n{\n", cns, cname, pname);
        } else {
            fprintf(cs_file, "\n// Namespace: %s\nclass %s\n{\n", cns, cname);
        }

        // Fields (check field_count at +0x110 before calling Class::GetFields)
        uint16_t f_count = 0;
        if (safe_read_val(klass_addr + 0x110, f_count) && f_count > 0) {
            void *f_iter = NULL;
            void *field = get_fields((void *)klass_addr, &f_iter);
            int field_guard = 0;
            while (field && field_guard++ < f_count) {
                uintptr_t fp_name = 0;
                int32_t f_off = 0;
                safe_read_val((uintptr_t)field + 0x00, fp_name);
                safe_read_val((uintptr_t)field + 0x18, f_off);
                if (!safe_read_cstr(fp_name, fname, sizeof(fname))) strcpy(fname, "<field>");
                fprintf(cs_file, "\t/* Field Offset: 0x%X */\n\tvar %s;\n", f_off, fname);
                out_fields++;
                field = get_fields((void *)klass_addr, &f_iter);
            }
        }

        // Methods (check method_count at +0x16 before calling Class::GetMethods)
        uint16_t m_count = 0;
        if (safe_read_val(klass_addr + 0x16, m_count) && m_count > 0) {
            void *m_iter = NULL;
            void *method = get_methods((void *)klass_addr, &m_iter);
            int method_guard = 0;
            while (method && method_guard++ < m_count) {
                uintptr_t m_ptr = 0;
                safe_read_val((uintptr_t)method + off_method_ptr, m_ptr);
                if (!safe_get_method_name((uintptr_t)method, method_get_name, mname, sizeof(mname))) {
                    strcpy(mname, "<method>");
                }

                uintptr_t rva = (m_ptr >= img.base) ? (m_ptr - img.base) : 0;
                fprintf(cs_file, "\t// RVA: 0x%llX Offset: 0x%llX VA: 0x%llX\n",
                        (unsigned long long)rva, (unsigned long long)rva, (unsigned long long)m_ptr);
                fprintf(cs_file, "\tvoid %s();\n", mname);

                if (rva > 0) {
                    if (!first_json) fputs(",\n", json_file);
                    first_json = false;
                    char full_name[512];
                    if (cns[0]) snprintf(full_name, sizeof(full_name), "%s.%s$$%s", cns, cname, mname);
                    else snprintf(full_name, sizeof(full_name), "%s$$%s", cname, mname);

                    fprintf(json_file, "    {\"Address\": %llu, \"Name\": ", (unsigned long long)rva);
                    write_json_escaped(json_file, full_name);
                    fputs(", \"Signature\": ", json_file);
                    write_json_escaped(json_file, mname);
                    fputs("}", json_file);
                }

                out_methods++;
                method = get_methods((void *)klass_addr, &m_iter);
            }
        }

        fputs("}\n", cs_file);
    }

    fputs("\n  ]\n}\n", json_file);
    return true;
}

// ============================================================================
// Standard IL2CPP Dumper (Fallback for any normal Unity IPA)
// ============================================================================

static bool dump_standard_il2cpp(const ImageRange &img, FILE *cs_file, FILE *json_file, FILE *sum_file,
                                 uint64_t &out_classes, uint64_t &out_methods, uint64_t &out_fields) {
    fn_domain_get domain_get = (fn_domain_get)dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    fn_domain_get_assemblies domain_get_assemblies = (fn_domain_get_assemblies)dlsym(RTLD_DEFAULT, "il2cpp_domain_get_assemblies");
    fn_assembly_get_image assembly_get_image = (fn_assembly_get_image)dlsym(RTLD_DEFAULT, "il2cpp_assembly_get_image");
    fn_image_get_class_count image_get_class_count = (fn_image_get_class_count)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class_count");
    fn_image_get_class image_get_class = (fn_image_get_class)dlsym(RTLD_DEFAULT, "il2cpp_image_get_class");
    fn_class_get_name class_get_name = (fn_class_get_name)dlsym(RTLD_DEFAULT, "il2cpp_class_get_name");
    fn_class_get_namespace class_get_namespace = (fn_class_get_namespace)dlsym(RTLD_DEFAULT, "il2cpp_class_get_namespace");
    fn_class_get_methods class_get_methods = (fn_class_get_methods)dlsym(RTLD_DEFAULT, "il2cpp_class_get_methods");
    fn_class_get_fields class_get_fields = (fn_class_get_fields)dlsym(RTLD_DEFAULT, "il2cpp_class_get_fields");
    fn_field_get_name field_get_name = (fn_field_get_name)dlsym(RTLD_DEFAULT, "il2cpp_field_get_name");
    fn_field_get_offset field_get_offset = (fn_field_get_offset)dlsym(RTLD_DEFAULT, "il2cpp_field_get_offset");
    fn_field_get_type field_get_type = (fn_field_get_type)dlsym(RTLD_DEFAULT, "il2cpp_field_get_type");
    fn_method_get_name method_get_name = (fn_method_get_name)dlsym(RTLD_DEFAULT, "il2cpp_method_get_name");
    fn_method_get_param_count method_get_param_count = (fn_method_get_param_count)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param_count");
    fn_method_get_param method_get_param = (fn_method_get_param)dlsym(RTLD_DEFAULT, "il2cpp_method_get_param");
    fn_method_get_return_type method_get_return_type = (fn_method_get_return_type)dlsym(RTLD_DEFAULT, "il2cpp_method_get_return_type");
    fn_type_get_name type_get_name = (fn_type_get_name)dlsym(RTLD_DEFAULT, "il2cpp_type_get_name");
    fn_free il2cpp_free = (fn_free)dlsym(RTLD_DEFAULT, "il2cpp_free");

    if (!domain_get || !domain_get_assemblies || !assembly_get_image || !image_get_class_count || !image_get_class) {
        return false;
    }

    void *domain = domain_get();
    if (!domain) return false;
    size_t asm_count = 0;
    void **assemblies = domain_get_assemblies(domain, &asm_count);

    fprintf(sum_file, "Mode: Standard IL2CPP API\n");
    fprintf(sum_file, "Image: %s\n", img.name);
    fprintf(sum_file, "Base: 0x%llX | Slide: 0x%llX\n", (unsigned long long)img.base, (unsigned long long)img.slide);
    fprintf(sum_file, "Assemblies: %zu\n", asm_count);

    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    for (size_t a = 0; a < asm_count; a++) {
        void *image = assembly_get_image(assemblies[a]);
        if (!image) continue;
        size_t cls_count = image_get_class_count(image);

        update_status([NSString stringWithFormat:@"Đang quét assembly %zu / %zu (%zu classes)...", a + 1, asm_count, cls_count], NO, nil);

        for (size_t c = 0; c < cls_count; c++) {
            void *klass = image_get_class(image, c);
            if (!klass) continue;
            const char *cname = class_get_name ? class_get_name(klass) : "Unknown";
            const char *cns = class_get_namespace ? class_get_namespace(klass) : "";
            out_classes++;

            fprintf(cs_file, "\n// Namespace: %s\nclass %s\n{\n", cns ? cns : "", cname ? cname : "Unknown");

            if (class_get_fields && field_get_name && field_get_offset) {
                void *f_iter = NULL;
                void *f = class_get_fields(klass, &f_iter);
                while (f) {
                    const char *fn = field_get_name(f);
                    size_t foff = field_get_offset(f);
                    char *ft_name = NULL;
                    if (field_get_type && type_get_name) {
                        void *ft = field_get_type(f);
                        if (ft) ft_name = type_get_name(ft);
                    }
                    fprintf(cs_file, "\t/* Field Offset: 0x%zX */\n\t%s %s;\n", foff, ft_name ? ft_name : "var", fn ? fn : "field");
                    if (ft_name && il2cpp_free) il2cpp_free(ft_name);
                    out_fields++;
                    f = class_get_fields(klass, &f_iter);
                }
            }

            if (class_get_methods && method_get_name) {
                void *m_iter = NULL;
                void *m = class_get_methods(klass, &m_iter);
                while (m) {
                    uintptr_t m_ptr = 0;
                    safe_read_val((uintptr_t)m, m_ptr);
                    const char *mn = method_get_name(m);
                    uintptr_t rva = (m_ptr >= img.base) ? (m_ptr - img.base) : 0;

                    char *ret_name = NULL;
                    if (method_get_return_type && type_get_name) {
                        void *rt = method_get_return_type(m);
                        if (rt) ret_name = type_get_name(rt);
                    }

                    fprintf(cs_file, "\t// RVA: 0x%llX Offset: 0x%llX VA: 0x%llX\n",
                            (unsigned long long)rva, (unsigned long long)rva, (unsigned long long)m_ptr);
                    fprintf(cs_file, "\t%s %s(", ret_name ? ret_name : "void", mn ? mn : "method");

                    if (method_get_param_count && method_get_param && type_get_name) {
                        uint32_t pc = method_get_param_count(m);
                        for (uint32_t p = 0; p < pc; p++) {
                            void *pt = method_get_param(m, p);
                            char *pt_name = pt ? type_get_name(pt) : NULL;
                            fprintf(cs_file, "%s%s arg%u", p > 0 ? ", " : "", pt_name ? pt_name : "object", p);
                            if (pt_name && il2cpp_free) il2cpp_free(pt_name);
                        }
                    }
                    fputs(");\n", cs_file);
                    if (ret_name && il2cpp_free) il2cpp_free(ret_name);

                    if (rva > 0) {
                        if (!first_json) fputs(",\n", json_file);
                        first_json = false;
                        char full_name[512];
                        if (cns && cns[0]) snprintf(full_name, sizeof(full_name), "%s.%s$$%s", cns, cname, mn);
                        else snprintf(full_name, sizeof(full_name), "%s$$%s", cname, mn);

                        fprintf(json_file, "    {\"Address\": %llu, \"Name\": ", (unsigned long long)rva);
                        write_json_escaped(json_file, full_name);
                        fputs(", \"Signature\": ", json_file);
                        write_json_escaped(json_file, mn);
                        fputs("}", json_file);
                    }
                    out_methods++;
                    m = class_get_methods(klass, &m_iter);
                }
            }
            fputs("}\n", cs_file);
        }
    }

    fputs("\n  ]\n}\n", json_file);
    return true;
}

// ============================================================================
// Dump Orchestrator
// ============================================================================

static void start_dump_async(void) {
    if (g_is_dumping) return;
    g_is_dumping = true;
    update_status(@"Đang tìm UnityFramework...", NO, nil);

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        ImageRange img;
        if (!find_unity_image(img)) {
            update_status(@"Không tìm thấy UnityFramework / libil2cpp!", YES, nil);
            g_is_dumping = false;
            return;
        }

        NSString *docsDir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *workDir = [docsDir stringByAppendingPathComponent:@"IL2CPPDump"];
        [[NSFileManager defaultManager] createDirectoryAtPath:workDir withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *csPath = [workDir stringByAppendingPathComponent:@"dump.cs"];
        NSString *jsonPath = [workDir stringByAppendingPathComponent:@"script.json"];
        NSString *sumPath = [workDir stringByAppendingPathComponent:@"summary.txt"];
        NSString *zipPath = [docsDir stringByAppendingPathComponent:@"IL2CPPDump.zip"];

        FILE *cs_file = fopen([csPath UTF8String], "w");
        FILE *json_file = fopen([jsonPath UTF8String], "w");
        FILE *sum_file = fopen([sumPath UTF8String], "w");

        if (!cs_file || !json_file || !sum_file) {
            if (cs_file) fclose(cs_file);
            if (json_file) fclose(json_file);
            if (sum_file) fclose(sum_file);
            update_status(@"Lỗi tạo file trong Documents!", YES, nil);
            g_is_dumping = false;
            return;
        }

        uint64_t classes = 0, methods = 0, fields = 0;
        bool ok = false;

        if (dlsym(RTLD_DEFAULT, "il2cpp_domain_get") != NULL) {
            ok = dump_standard_il2cpp(img, cs_file, json_file, sum_file, classes, methods, fields);
        } else {
            ok = dump_petit_planet(img, cs_file, json_file, sum_file, classes, methods, fields);
        }

        fprintf(sum_file, "Total Classes: %llu\nTotal Methods: %llu\nTotal Fields: %llu\n",
                (unsigned long long)classes, (unsigned long long)methods, (unsigned long long)fields);

        fclose(cs_file);
        fclose(json_file);
        fclose(sum_file);

        if (!ok) {
            g_is_dumping = false;
            return;
        }

        update_status(@"Đang nén thành file ZIP...", NO, nil);
        const char *paths[3] = {[csPath UTF8String], [jsonPath UTF8String], [sumPath UTF8String]};
        const char *names[3] = {"dump.cs", "script.json", "summary.txt"};
        bool zipped = create_zip_from_files([zipPath UTF8String], paths, names, 3);

        if (zipped) {
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:zipPath error:nil];
            double mb = [attrs fileSize] / (1024.0 * 1024.0);
            NSString *msg = [NSString stringWithFormat:@"Xong! %llu classes, %llu methods (%.2f MB ZIP)",
                             (unsigned long long)classes, (unsigned long long)methods, mb];
            update_status(msg, YES, zipPath);
        } else {
            update_status(@"Lỗi nén file ZIP!", YES, nil);
        }

        g_is_dumping = false;
    });
}

// ============================================================================
// Floating Overlay Menu (UIKit)
// ============================================================================

@interface DumperOverlayController : NSObject
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *startButton;
@property (nonatomic, strong) UIButton *shareButton;
@property (nonatomic, strong) UIButton *toggleButton;
@property (nonatomic, strong) NSString *latestZipPath;
@property (nonatomic, assign) BOOL expanded;
@end

@implementation DumperOverlayController

+ (instancetype)shared {
    static DumperOverlayController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[DumperOverlayController alloc] init];
    });
    return inst;
}

- (UIWindow *)activeWindow {
    if (@available(iOS 13.0, *)) {
        for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive) {
                for (UIWindow *w in scene.windows) {
                    if (w.isKeyWindow) return w;
                }
                if (scene.windows.count > 0) return scene.windows.firstObject;
            }
        }
    }
    return [UIApplication sharedApplication].windows.firstObject;
}

- (void)installOverlay {
    UIWindow *win = [self activeWindow];
    if (!win || self.panel) return;

    self.expanded = YES;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(20, 60, 270, 155)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
    self.panel.layer.cornerRadius = 12;
    self.panel.layer.borderWidth = 1.0;
    self.panel.layer.borderColor = [UIColor colorWithRed:0.2 green:0.7 blue:1.0 alpha:0.8].CGColor;
    self.panel.layer.zPosition = 99999;

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.panel addGestureRecognizer:pan];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 200, 22)];
    title.text = @"IL2CPP Dumper (MHY01)";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:13];
    [self.panel addSubview:title];

    self.toggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.toggleButton.frame = CGRectMake(232, 6, 28, 24);
    [self.toggleButton setTitle:@"—" forState:UIControlStateNormal];
    [self.toggleButton setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    [self.toggleButton addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.toggleButton];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 34, 246, 42)];
    self.statusLabel.text = @"Sẵn sàng. Vào game xong bấm /start để quét toàn bộ offset.";
    self.statusLabel.textColor = [UIColor colorWithWhite:0.9 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:11.5];
    self.statusLabel.numberOfLines = 3;
    [self.panel addSubview:self.statusLabel];

    self.startButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.startButton.frame = CGRectMake(12, 84, 118, 34);
    self.startButton.backgroundColor = [UIColor colorWithRed:0.15 green:0.55 blue:0.95 alpha:1.0];
    self.startButton.layer.cornerRadius = 8;
    [self.startButton setTitle:@"/start" forState:UIControlStateNormal];
    [self.startButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.startButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.startButton addTarget:self action:@selector(onStartTap) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.startButton];

    self.shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.shareButton.frame = CGRectMake(140, 84, 118, 34);
    self.shareButton.backgroundColor = [UIColor colorWithRed:0.18 green:0.72 blue:0.42 alpha:1.0];
    self.shareButton.layer.cornerRadius = 8;
    [self.shareButton setTitle:@"Chia sẻ ZIP" forState:UIControlStateNormal];
    [self.shareButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.shareButton.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    self.shareButton.enabled = NO;
    self.shareButton.alpha = 0.45;
    [self.shareButton addTarget:self action:@selector(onShareTap) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.shareButton];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(12, 126, 246, 20)];
    hint.text = @"Kéo để di chuyển • Xuất dump.cs + script.json";
    hint.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    hint.font = [UIFont systemFontOfSize:10];
    [self.panel addSubview:hint];

    [win addSubview:self.panel];

    __weak typeof(self) weakSelf = self;
    g_status_callback = ^(NSString *status, BOOL done, NSString *zipPath) {
        weakSelf.statusLabel.text = status;
        if (done) {
            weakSelf.startButton.enabled = YES;
            weakSelf.startButton.alpha = 1.0;
            if (zipPath) {
                weakSelf.latestZipPath = zipPath;
                weakSelf.shareButton.enabled = YES;
                weakSelf.shareButton.alpha = 1.0;
            }
        }
    };
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    CGPoint tr = [pan translationInView:self.panel.superview];
    self.panel.center = CGPointMake(self.panel.center.x + tr.x, self.panel.center.y + tr.y);
    [pan setTranslation:CGPointZero inView:self.panel.superview];
}

- (void)togglePanel {
    self.expanded = !self.expanded;
    CGRect f = self.panel.frame;
    if (self.expanded) {
        f.size.height = 155;
        [self.toggleButton setTitle:@"—" forState:UIControlStateNormal];
    } else {
        f.size.height = 36;
        [self.toggleButton setTitle:@"+" forState:UIControlStateNormal];
    }
    self.panel.frame = f;
    for (UIView *sub in self.panel.subviews) {
        if (sub.frame.origin.y >= 34) sub.hidden = !self.expanded;
    }
}

- (void)onStartTap {
    self.startButton.enabled = NO;
    self.startButton.alpha = 0.5;
    start_dump_async();
}

- (void)onShareTap {
    if (!self.latestZipPath) return;
    NSURL *url = [NSURL fileURLWithPath:self.latestZipPath];
    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    UIViewController *root = [self activeWindow].rootViewController;
    while (root.presentedViewController) root = root.presentedViewController;
    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        vc.popoverPresentationController.sourceView = self.shareButton;
        vc.popoverPresentationController.sourceRect = self.shareButton.bounds;
    }
    [root presentViewController:vc animated:YES completion:nil];
}

@end

// ============================================================================
// Constructor Entrypoint
// ============================================================================

__attribute__((constructor))
static void dylib_init(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [[DumperOverlayController shared] installOverlay];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [[DumperOverlayController shared] installOverlay];
        });
    });
}
