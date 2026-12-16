#include "mhy_dumper.hpp"
#include "mhy_scanner.hpp"
#include "zip_writer.hpp"

#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <string>
#include <unordered_set>
#include <vector>

namespace {

constexpr uint32_t MHY_MAGIC = 0x0159484DU; // "MHY\x01"

inline uint64_t apply_op64(uint64_t val, MhyOp op, uint64_t key) {
    switch (op) {
        case MhyOp::EOR: return val ^ key;
        case MhyOp::ADD: return val + key;
        case MhyOp::SUB: return val - key;
        default: return val;
    }
}

inline uint32_t apply_op32(uint32_t val, MhyOp op, uint32_t key) {
    switch (op) {
        case MhyOp::EOR: return val ^ key;
        case MhyOp::ADD: return val + key;
        case MhyOp::SUB: return val - key;
        default: return val;
    }
}

inline uint16_t apply_op16(uint16_t val, MhyOp op, uint16_t key) {
    switch (op) {
        case MhyOp::EOR: return (uint16_t)(val ^ key);
        case MhyOp::ADD: return (uint16_t)(val + key);
        case MhyOp::SUB: return (uint16_t)(val - key);
        default: return val;
    }
}

class DataSource {
public:
    uintptr_t ram_base = 0;
    FILE *file = nullptr;
    size_t file_size = 0;

    ~DataSource() {
        if (file) fclose(file);
    }

    bool read_at(uint64_t offset, void *out, size_t size) const {
        if (ram_base >= 0x10000ULL) {
            return safe_read(ram_base + (uintptr_t)offset, out, size);
        }
        if (file && offset + size <= file_size) {
            if (fseeko(file, (off_t)offset, SEEK_SET) != 0) return false;
            return fread(out, 1, size, file) == size;
        }
        return false;
    }

    template <typename T>
    bool read_val(uint64_t offset, T &out) const {
        return read_at(offset, &out, sizeof(T));
    }
};

bool open_metadata_source(const ImageRange &img, const char *bundle_path, const MhyConfig &cfg, DataSource &src, FILE *log_file) {
    // 1. Prefer immutable global-metadata.dat on disk first
    if (bundle_path && bundle_path[0]) {
        std::string meta_path = std::string(bundle_path) + "/Data/Managed/Metadata/global-metadata.dat";
        FILE *f = fopen(meta_path.c_str(), "rb");
        if (f) {
            fseeko(f, 0, SEEK_END);
            off_t sz = ftello(f);
            fseeko(f, 0, SEEK_SET);
            uint32_t magic = 0;
            if (sz > 0x100000 && fread(&magic, 4, 1, f) == 1 && magic == MHY_MAGIC) {
                src.file = f;
                src.file_size = (size_t)sz;
                if (log_file) fprintf(log_file, "[MHY] Using global-metadata.dat from disk (%zu bytes)\n", src.file_size);
                return true;
            }
            fclose(f);
        }
    }

    // 2. Fallback to s_GlobalMetadata in RAM
    uintptr_t meta_ptr = 0;
    if (safe_read_val(img.base + cfg.rva_global_metadata_ptr, meta_ptr) && meta_ptr >= 0x10000ULL) {
        meta_ptr = untag_ptr(meta_ptr);
        uint32_t magic = 0;
        if (safe_read_val(meta_ptr, magic) && magic == MHY_MAGIC) {
            src.ram_base = meta_ptr;
            if (log_file) fprintf(log_file, "[MHY] Using s_GlobalMetadata in RAM at 0x%llX\n", (unsigned long long)meta_ptr);
            return true;
        }
    }
    return false;
}

bool open_binary_source(const ImageRange &img, DataSource &src, FILE *log_file) {
    if (img.name[0]) {
        FILE *f = fopen(img.name, "rb");
        if (f) {
            fseeko(f, 0, SEEK_END);
            off_t sz = ftello(f);
            fseeko(f, 0, SEEK_SET);
            if (sz > 0x100000LL) {
                src.file = f;
                src.file_size = (size_t)sz;
                if (log_file) fprintf(log_file, "[MHY] Using UnityFramework on disk (%zu bytes)\n", src.file_size);
                return true;
            }
            fclose(f);
        }
    }
    src.ram_base = img.base;
    if (log_file) fprintf(log_file, "[MHY] Using UnityFramework in RAM at 0x%llX\n", (unsigned long long)img.base);
    return true;
}

std::string decode_mhy_string(const DataSource &meta, const MhyConfig &cfg, uint64_t idx) {
    if ((int32_t)idx == -1) return "";
    if ((idx >> 63) != 0) return "";
    uint32_t len = (uint32_t)((idx >> 24) & 0xFFU);
    if (len == 0) return "";
    uint32_t off = (uint32_t)(idx & 0xFFFFFFU);
    uint64_t base_off = (uint64_t)cfg.meta_string_base + off;
    uint32_t nq = (len + 7U) >> 3;
    if (nq > 32U) return "";

    uint64_t ciphers[32];
    if (!meta.read_at(base_off, ciphers, (size_t)nq * 8)) return "";

    uint32_t w11 = (uint32_t)((idx >> 32) ^ idx);
    uint64_t key = (uint64_t)w11 * cfg.str_mul + cfg.str_init_add;

    char out[260];
    for (uint32_t j = 0; j < nq; j++) {
        uint64_t plain = ciphers[j] ^ key;
        memcpy(out + j * 8, &plain, 8);
        w11 = (uint32_t)(w11 + cfg.str_step_w);
        key = (uint64_t)w11 * cfg.str_mul + cfg.str_step_add;
    }
    out[len] = '\0';
    return std::string(out, len);
}

bool is_clean_ascii_ident(const std::string &s) {
    if (s.empty()) return false;
    for (unsigned char c : s) {
        if (c < 0x20 || c > 0x7E) return false;
    }
    return true;
}

bool validate_mhy_config(const DataSource &meta, const MhyConfig &cfg, FILE *log_file) {
    if (cfg.total_typedefs == 0 || cfg.total_typedefs > 500000U) return false;
    uint32_t sample_n = cfg.total_typedefs < 300U ? cfg.total_typedefs : 300U;
    uint32_t valid_names = 0;
    uint32_t valid_bounds = 0;

    uint8_t td_buf[128];
    if (cfg.meta_typedef_stride > sizeof(td_buf)) return false;

    for (uint32_t i = 0; i < sample_n; i++) {
        uint64_t td_pos = (uint64_t)cfg.meta_typedef_base + (uint64_t)i * cfg.meta_typedef_stride;
        if (!meta.read_at(td_pos, td_buf, cfg.meta_typedef_stride)) continue;

        uint64_t raw_name = 0, raw_ns = 0;
        memcpy(&raw_name, td_buf + cfg.td_name_off, 8);
        memcpy(&raw_ns, td_buf + cfg.td_ns_off, 8);

        std::string cname = decode_mhy_string(meta, cfg, apply_op64(raw_name, cfg.td_name_op, cfg.td_name_key));
        std::string cns = decode_mhy_string(meta, cfg, apply_op64(raw_ns, cfg.td_ns_op, cfg.td_ns_key));

        if (is_clean_ascii_ident(cname) && (cns.empty() || is_clean_ascii_ident(cns))) {
            valid_names++;
        }

        uint32_t raw_mstart = 0;
        uint16_t raw_mcount = 0;
        memcpy(&raw_mstart, td_buf + cfg.td_mstart_off, 4);
        memcpy(&raw_mcount, td_buf + cfg.td_mcount_off, 2);
        int32_t m_start = (int32_t)apply_op32(raw_mstart, cfg.td_mstart_op, cfg.td_mstart_key);
        uint16_t m_count = apply_op16(raw_mcount, cfg.td_mcount_op, cfg.td_mcount_key);
        if (m_count == 0 || (m_start >= 0 && (uint64_t)m_start + m_count <= cfg.total_methods)) {
            valid_bounds++;
        }

        if (i < 5 && log_file) {
            fprintf(log_file, "[VALIDATE] Sample[%u]: '%s.%s' mStart=%d mCount=%u\n",
                    i, cns.c_str(), cname.c_str(), m_start, m_count);
        }
    }

    if (log_file) {
        fprintf(log_file, "[VALIDATE] clean_names=%u/%u, valid_bounds=%u/%u\n",
                valid_names, sample_n, valid_bounds, sample_n);
    }
    return valid_names >= (sample_n * 70 / 100) && valid_bounds >= (sample_n * 85 / 100);
}

uint64_t resolve_rva_from_uf(const ImageRange &img, const DataSource &uf_src, const MhyConfig &cfg, uint32_t method_idx) {
    uint64_t raw = 0;
    if (!uf_src.read_val((uint64_t)cfg.rva_method_pointers + (uint64_t)method_idx * 8ULL, raw)) {
        return 0;
    }
    if (raw == 0) return 0;

    uint64_t text_max_rva = (img.text_end > img.base) ? (uint64_t)(img.text_end - img.base) : 0x20000000ULL;

    if (uf_src.file != nullptr) {
        if ((raw & 0x8000000000000000ULL) != 0) return 0;
        uint64_t rva = raw & 0xFFFFFFFFULL;
        return (rva > 0 && rva < text_max_rva) ? rva : 0;
    }

    if (raw >= img.text_start && raw < img.text_end) {
        return raw - img.base;
    }
    uintptr_t pac_clean = (uintptr_t)(raw & 0x0000007FFFFFFFFFULL);
    if (pac_clean >= img.text_start && pac_clean < img.text_end) {
        return pac_clean - img.base;
    }
    uint64_t low32 = raw & 0xFFFFFFFFULL;
    if (low32 > 0x4000ULL && low32 < text_max_rva) {
        return low32;
    }
    return 0;
}

std::string get_typedef_name_only(const DataSource &meta, const MhyConfig &cfg, uint32_t td_idx) {
    if (td_idx >= cfg.total_typedefs) return "object";
    uint64_t td_pos = (uint64_t)cfg.meta_typedef_base + (uint64_t)td_idx * cfg.meta_typedef_stride;
    uint64_t raw_name = 0;
    if (!meta.read_val(td_pos + cfg.td_name_off, raw_name)) return "object";
    std::string s = decode_mhy_string(meta, cfg, apply_op64(raw_name, cfg.td_name_op, cfg.td_name_key));
    return s.empty() ? "object" : s;
}

uint64_t ptr_to_uf_offset(const ImageRange &img, const DataSource &uf_src, uint64_t raw_ptr) {
    if (raw_ptr == 0) return 0;
    if (uf_src.file != nullptr) {
        if ((raw_ptr & 0x8000000000000000ULL) != 0) return 0;
        return raw_ptr & 0xFFFFFFFFULL;
    }
    uintptr_t clean = (uintptr_t)(raw_ptr & 0x0000007FFFFFFFFFULL);
    if (clean >= img.base) return (uint64_t)(clean - img.base);
    return raw_ptr & 0xFFFFFFFFULL;
}

std::string resolve_type_at_offset(const ImageRange &img, const DataSource &meta, const DataSource &uf_src, const MhyConfig &cfg, uint64_t tp_off, int depth = 0) {
    if (tp_off == 0 || depth > 3) return "var";
    uint8_t type_buf[16];
    if (!uf_src.read_at(tp_off, type_buf, sizeof(type_buf))) return "var";

    uint64_t data = 0;
    memcpy(&data, type_buf, 8);
    uint8_t t = type_buf[10];

    switch (t) {
        case 0x01: return "void";
        case 0x02: return "bool";
        case 0x03: return "char";
        case 0x04: return "sbyte";
        case 0x05: return "byte";
        case 0x06: return "short";
        case 0x07: return "ushort";
        case 0x08: return "int";
        case 0x09: return "uint";
        case 0x0A: return "long";
        case 0x0B: return "ulong";
        case 0x0C: return "float";
        case 0x0D: return "double";
        case 0x0E: return "string";
        case 0x0F: return "void*";
        case 0x10: return "ref";
        case 0x18: return "IntPtr";
        case 0x19: return "UIntPtr";
        case 0x1C: return "object";
        case 0x11:
        case 0x12: {
            uint32_t td_idx = (uint32_t)(data & 0xFFFFFFFFULL);
            return get_typedef_name_only(meta, cfg, td_idx);
        }
        case 0x15: {
            // Il2CppGenericClass*: +0x00 is pointer to base Il2CppType
            uint64_t gc_off = ptr_to_uf_offset(img, uf_src, data);
            uint64_t inner_tp_raw = 0;
            if (gc_off > 0 && uf_src.read_val(gc_off, inner_tp_raw)) {
                std::string base = resolve_type_at_offset(img, meta, uf_src, cfg, ptr_to_uf_offset(img, uf_src, inner_tp_raw), depth + 1);
                if (!base.empty() && base != "var") return base + "<T>";
            }
            return "GenericInst";
        }
        case 0x1D: {
            uint64_t elem_off = ptr_to_uf_offset(img, uf_src, data);
            std::string elem = resolve_type_at_offset(img, meta, uf_src, cfg, elem_off, depth + 1);
            return (elem != "var") ? (elem + "[]") : "Array";
        }
        case 0x14: return "ArrayND";
        case 0x13: return "T";
        case 0x1E: return "TM";
        default: return "var";
    }
}

std::string resolve_type_name(const ImageRange &img, const DataSource &meta, const DataSource &uf_src, const MhyConfig &cfg, uint32_t type_idx) {
    if (type_idx >= 500000U) return "var";
    uint64_t raw_tp = 0;
    if (!uf_src.read_val((uint64_t)cfg.rva_type_ptrs + (uint64_t)type_idx * 8ULL, raw_tp) || raw_tp == 0) {
        return "var";
    }
    return resolve_type_at_offset(img, meta, uf_src, cfg, ptr_to_uf_offset(img, uf_src, raw_tp), 0);
}

const char *method_access_str(uint16_t flags) {
    switch (flags & 0x0007U) {
        case 0x0006: return "public";
        case 0x0001: return "private";
        case 0x0004: return "protected";
        case 0x0003: return "internal";
        case 0x0005: return "protected internal";
        case 0x0002: return "private protected";
        default: return "private";
    }
}

// Tier 3 Fallback: Safe Read-Only Live RAM Class Walker (if metadata decryption fails on an unknown build)
bool dump_live_ram_classes(
    const ImageRange &img,
    const MhyConfig &cfg,
    FILE *cs_file,
    FILE *json_file,
    FILE *sum_file,
    FILE *log_file,
    DumpStats &stats,
    DumpProgressFn progress_cb) {

    uintptr_t td_table = 0, type_table = 0;
    safe_read_val(img.base + cfg.rva_typedef_table, td_table);
    safe_read_val(img.base + cfg.rva_type_table, type_table);
    td_table = untag_ptr(td_table);
    type_table = untag_ptr(type_table);

    if (td_table < 0x10000ULL && type_table < 0x10000ULL) {
        if (log_file) fprintf(log_file, "[LIVE] No initialized class tables in RAM.\n");
        return false;
    }

    // Collect already-initialized non-NULL Il2CppClass* pointers
    std::unordered_set<uintptr_t> seen;
    std::vector<uintptr_t> classes;
    if (td_table >= 0x10000ULL) {
        uint32_t limit = (cfg.total_typedefs > 0 && cfg.total_typedefs < 500000U) ? cfg.total_typedefs : 250000U;
        for (uint32_t i = 0; i < limit; i++) {
            uintptr_t k = 0;
            if (safe_read_val(td_table + (uintptr_t)i * 8, k)) {
                k = untag_ptr(k);
                if (k >= 0x10000ULL && (k & 7ULL) == 0 && seen.insert(k).second) classes.push_back(k);
            }
        }
    }

    if (log_file) fprintf(log_file, "[LIVE] Found %zu initialized Il2CppClass* in RAM.\n", classes.size());
    if (classes.empty()) return false;

    // Auto-calibrate Il2CppClass::name & namespaze on System.Object
    int off_name = -1, off_ns = -1;
    char buf[256];
    for (size_t idx = 0; idx < classes.size() && off_name < 0; idx++) {
        int found_sys = -1, found_obj = -1;
        for (int off = 0; off < 0x120; off += 8) {
            uintptr_t p = 0;
            if (safe_read_val(classes[idx] + off, p) && safe_read_cstr(p, buf, sizeof(buf))) {
                if (strcmp(buf, "System") == 0) found_sys = off;
                else if (strcmp(buf, "Object") == 0) found_obj = off;
            }
        }
        if (found_sys >= 0 && found_obj >= 0) {
            off_ns = found_sys;
            off_name = found_obj;
        }
    }
    if (off_name < 0) off_name = 0xA0;
    if (off_ns < 0) off_ns = 0xD0;

    fprintf(sum_file, "Mode: Live RAM Class Walker (Fallback)\n");
    fprintf(sum_file, "Initialized Classes Found: %zu (name=+0x%X, ns=+0x%X)\n", classes.size(), off_name, off_ns);
    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    char cname[256], cns[256], mname[256];
    for (size_t idx = 0; idx < classes.size(); idx++) {
        if ((idx % 1000) == 0 && progress_cb) {
            char msg[128];
            snprintf(msg, sizeof(msg), "Live RAM: %zu / %zu classes...", idx, classes.size());
            progress_cb(msg, (float)idx / (float)classes.size());
        }
        uintptr_t k = classes[idx];
        uintptr_t p_name = 0, p_ns = 0;
        safe_read_val(k + off_name, p_name);
        safe_read_val(k + off_ns, p_ns);
        if (!safe_read_cstr(p_name, cname, sizeof(cname))) continue;
        if (!safe_read_cstr(p_ns, cns, sizeof(cns))) cns[0] = '\0';

        stats.classes++;
        fprintf(cs_file, "\n// Namespace: %s\nclass %s\n{\n", cns, cname);

        // Read already-initialized fields at +0x58, count at +0x110 (stride 0x20: name@0x10, offset@0x18)
        uint16_t f_count = 0;
        uintptr_t fields_ptr = 0;
        if (safe_read_val(k + 0x110, f_count) && f_count > 0 && f_count < 4096 &&
            safe_read_val(k + 0x58, fields_ptr)) {
            fields_ptr = untag_ptr(fields_ptr);
            if (fields_ptr >= 0x10000ULL) {
                char fname[256];
                for (uint16_t f = 0; f < f_count; f++) {
                    uintptr_t f_addr = fields_ptr + (uintptr_t)f * 0x20ULL;
                    uintptr_t f_parent = 0, fp_name = 0;
                    int32_t f_off = 0;
                    safe_read_val(f_addr + 0x08, f_parent);
                    safe_read_val(f_addr + 0x10, fp_name);
                    safe_read_val(f_addr + 0x18, f_off);
                    if (safe_read_cstr(fp_name, fname, sizeof(fname))) {
                        fprintf(cs_file, "\tvar %s; // raw=0x%X\n", fname, (uint32_t)f_off);
                        stats.fields++;
                    }
                }
            }
        }

        // Read already-initialized MethodInfo** at +0x78, count at +0x120
        uint16_t m_count = 0;
        uintptr_t methods_ptr = 0;
        if (safe_read_val(k + 0x120, m_count) && m_count > 0 && m_count < 4096 &&
            safe_read_val(k + 0x78, methods_ptr)) {
            methods_ptr = untag_ptr(methods_ptr);
            if (methods_ptr >= 0x10000ULL) {
                for (uint16_t m = 0; m < m_count; m++) {
                    uintptr_t m_addr = 0;
                    if (!safe_read_val(methods_ptr + (uintptr_t)m * 8, m_addr)) continue;
                    m_addr = untag_ptr(m_addr);
                    if (m_addr < 0x10000ULL) continue;

                    // Verify MethodInfo->klass (+0x10) matches k
                    uintptr_t m_klass = 0;
                    if (!safe_read_val(m_addr + 0x10, m_klass) || untag_ptr(m_klass) != k) continue;

                    uintptr_t m_ptr = 0, clean_ptr = 0;
                    uint64_t rva = 0;
                    for (int ptr_off : {0x20, 0x08}) {
                        if (safe_read_val(m_addr + ptr_off, m_ptr)) {
                            uintptr_t cand = (uintptr_t)(m_ptr & 0x0000007FFFFFFFFFULL);
                            if (cand >= img.text_start && cand < img.text_end) {
                                clean_ptr = cand;
                                rva = cand - img.base;
                                break;
                            }
                        }
                    }

                    mname[0] = '\0';
                    uintptr_t cache_ptr = 0, np = 0;
                    if (safe_read_val(m_addr + 0x38, cache_ptr) && untag_ptr(cache_ptr) >= 0x10000ULL &&
                        safe_read_val(untag_ptr(cache_ptr) + 0x10, np)) {
                        safe_read_cstr(np, mname, sizeof(mname));
                    }
                    if (!mname[0]) snprintf(mname, sizeof(mname), "Method_%u", m);

                    fprintf(cs_file, "\t// RVA: 0x%llX Offset: 0x%llX VA: 0x%llX\n\tvoid %s() { }\n",
                            (unsigned long long)rva, (unsigned long long)rva, (unsigned long long)clean_ptr, mname);
                    stats.methods++;
                    if (rva > 0) {
                        stats.methods_with_rva++;
                        if (!first_json) fputs(",\n", json_file);
                        first_json = false;
                        std::string full = cns[0] ? (std::string(cns) + "." + cname + "$$" + mname) : (std::string(cname) + "$$" + mname);
                        fprintf(json_file, "    {\"Address\": %llu, \"Name\": ", (unsigned long long)rva);
                        write_json_escaped(json_file, full.c_str());
                        fputs(", \"Signature\": ", json_file);
                        write_json_escaped(json_file, mname);
                        fputs("}", json_file);
                    }
                }
            }
        }
        fputs("}\n", cs_file);
    }

    fputs("\n  ]\n}\n", json_file);
    return true;
}

} // namespace

bool is_mhy_petit_planet(const ImageRange &img, const char *bundle_path) {
    MhyConfig cfg;
    init_default_petit_planet_v1_config(cfg);
    DataSource meta;
    if (!open_metadata_source(img, bundle_path, cfg, meta, nullptr)) return false;
    uint32_t magic = 0;
    return meta.read_val(0, magic) && magic == MHY_MAGIC;
}

bool dump_mhy_petit_planet(
    const ImageRange &img,
    const char *bundle_path,
    FILE *cs_file,
    FILE *json_file,
    FILE *sum_file,
    FILE *log_file,
    DumpStats &stats,
    DumpProgressFn progress_cb) {

    memset(&stats, 0, sizeof(stats));

    if (progress_cb) progress_cb("Đang quét cấu trúc UnityFramework...", 0.03f);
    MhyConfig cfg;
    discover_mhy_config(img, cfg, log_file);

    DataSource meta_src;
    if (!open_metadata_source(img, bundle_path, cfg, meta_src, log_file)) {
        if (log_file) fprintf(log_file, "[ERROR] Failed to open MHY01 metadata source.\n");
        return false;
    }

    uint8_t head16[16] = {0};
    if (meta_src.read_at(0, head16, 16) && log_file) {
        fprintf(log_file, "[MHY] Metadata head16: %02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X-%02X\n",
                head16[0], head16[1], head16[2], head16[3], head16[4], head16[5], head16[6], head16[7],
                head16[8], head16[9], head16[10], head16[11], head16[12], head16[13], head16[14], head16[15]);
    }

    if (meta_src.file_size > cfg.meta_fielddef_base && cfg.meta_fielddef_stride > 0) {
        uint32_t max_fields = (uint32_t)((meta_src.file_size - cfg.meta_fielddef_base) / cfg.meta_fielddef_stride);
        if (max_fields > cfg.total_fields) cfg.total_fields = max_fields;
    }

    // Validate discovered/default MHY01 config before dumping
    if (!validate_mhy_config(meta_src, cfg, log_file)) {
        if (log_file) fprintf(log_file, "[WARN] Direct MHY01 validation failed; switching to Live RAM Class Walker.\n");
        fprintf(sum_file, "[DIAG] Direct MHY01 validation failed (0..300 check). See dump_log.txt.\n");
        fprintf(sum_file, "[DIAG] tdBase=0x%X (N=%u) strBase=0x%X mdBase=0x%X (M=%u) fdBase=0x%X mpRVA=0x%llX\n",
                cfg.meta_typedef_base, cfg.total_typedefs, cfg.meta_string_base,
                cfg.meta_methoddef_base, cfg.total_methods, cfg.meta_fielddef_base,
                (unsigned long long)cfg.rva_method_pointers);
        return dump_live_ram_classes(img, cfg, cs_file, json_file, sum_file, log_file, stats, progress_cb);
    }

    DataSource uf_src;
    if (!open_binary_source(img, uf_src, log_file)) {
        if (log_file) fprintf(log_file, "[ERROR] Failed to open UnityFramework binary source.\n");
        return false;
    }

    fprintf(sum_file, "Mode: Petit Planet (MHY01 Auto-Verified Direct Decoder)\n");
    fprintf(sum_file, "Scanner Used: %s\n", cfg.discovered ? "YES (dynamic ARM64)" : "Default v1.0.0");
    fprintf(sum_file, "Image: %s\n", img.name);
    fprintf(sum_file, "Base: 0x%llX | Slide: 0x%llX\n", (unsigned long long)img.base, (unsigned long long)img.slide);
    fprintf(sum_file, "Text: 0x%llX - 0x%llX\n", (unsigned long long)img.text_start, (unsigned long long)img.text_end);

    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    uint8_t td_buf[128];
    uint8_t fd_buf[32];
    uint8_t md_buf[64];

    for (uint32_t i = 0; i < cfg.total_typedefs; i++) {
        if ((i % 1000) == 0 && progress_cb) {
            char msg[128];
            float pct = (float)i / (float)cfg.total_typedefs;
            snprintf(msg, sizeof(msg), "Đang dump: %u / %u classes (%.0f%%)...", i, cfg.total_typedefs, pct * 100.0f);
            progress_cb(msg, pct);
            usleep(100);
        }

        uint64_t td_pos = (uint64_t)cfg.meta_typedef_base + (uint64_t)i * cfg.meta_typedef_stride;
        if (!meta_src.read_at(td_pos, td_buf, cfg.meta_typedef_stride)) continue;

        uint64_t raw_name = 0, raw_ns = 0;
        memcpy(&raw_name, td_buf + cfg.td_name_off, 8);
        memcpy(&raw_ns, td_buf + cfg.td_ns_off, 8);

        std::string cname = decode_mhy_string(meta_src, cfg, apply_op64(raw_name, cfg.td_name_op, cfg.td_name_key));
        std::string cns = decode_mhy_string(meta_src, cfg, apply_op64(raw_ns, cfg.td_ns_op, cfg.td_ns_key));
        if (cname.empty()) cname = "<Unnamed>";

        uint32_t raw_parent = 0, raw_mstart = 0, raw_fstart = 0, td_flags = 0;
        uint16_t raw_mcount = 0, raw_fcount = 0;
        memcpy(&raw_parent, td_buf + cfg.td_parent_off, 4);
        memcpy(&raw_mstart, td_buf + cfg.td_mstart_off, 4);
        memcpy(&raw_fstart, td_buf + cfg.td_fstart_off, 4);
        memcpy(&raw_fcount, td_buf + cfg.td_fcount_off, 2);
        memcpy(&raw_mcount, td_buf + cfg.td_mcount_off, 2);
        memcpy(&td_flags, td_buf + cfg.td_flags_off, 4);

        int32_t parent_type_idx = (int32_t)apply_op32(raw_parent, cfg.td_parent_op, cfg.td_parent_key);
        int32_t m_start = (int32_t)apply_op32(raw_mstart, cfg.td_mstart_op, cfg.td_mstart_key);
        int32_t f_start = (int32_t)apply_op32(raw_fstart, cfg.td_fstart_op, cfg.td_fstart_key);
        uint16_t m_count = apply_op16(raw_mcount, cfg.td_mcount_op, cfg.td_mcount_key);
        uint16_t f_count = apply_op16(raw_fcount, cfg.td_fcount_op, cfg.td_fcount_key);

        std::string parent_name;
        if (parent_type_idx >= 0) {
            parent_name = resolve_type_name(img, meta_src, uf_src, cfg, (uint32_t)parent_type_idx);
        }

        const char *kind = "class";
        if (td_flags & 0x00000020U) kind = "interface";
        else if (parent_name == "Enum") kind = "enum";
        else if (parent_name == "ValueType") kind = "struct";

        stats.classes++;

        if (!parent_name.empty()) {
            fprintf(cs_file, "\n// Namespace: %s\n// TypeDefIndex: %u\n%s %s : %s\n{\n",
                    cns.c_str(), i, kind, cname.c_str(), parent_name.c_str());
        } else {
            fprintf(cs_file, "\n// Namespace: %s\n// TypeDefIndex: %u\n%s %s\n{\n",
                    cns.c_str(), i, kind, cname.c_str());
        }

        uint32_t w24 = 0, foff_start = 0;
        bool has_foff = false;
        if (f_count > 0 &&
            meta_src.read_val((uint64_t)cfg.meta_type_map_base + (uint64_t)i * 4ULL, w24) &&
            meta_src.read_val((uint64_t)cfg.meta_foff_hdr_base + (uint64_t)w24 * 0x0CULL + 8ULL, foff_start)) {
            has_foff = true;
        }

        for (uint16_t f = 0; f < f_count; f++) {
            int64_t f_idx = (int64_t)f_start + f;
            if (f_idx < 0 || f_idx >= (int64_t)cfg.total_fields) break;

            uint64_t f_pos = (uint64_t)cfg.meta_fielddef_base + (uint64_t)f_idx * cfg.meta_fielddef_stride;
            if (!meta_src.read_at(f_pos, fd_buf, cfg.meta_fielddef_stride)) continue;

            uint32_t raw_ftype = 0;
            uint64_t raw_fname = 0;
            memcpy(&raw_ftype, fd_buf + cfg.fd_type_off, 4);
            memcpy(&raw_fname, fd_buf + cfg.fd_name_off, 8);

            uint32_t ftype_idx = apply_op32(raw_ftype, cfg.fd_type_op, cfg.fd_type_key);
            std::string fname = decode_mhy_string(meta_src, cfg, apply_op64(raw_fname, cfg.fd_name_op, cfg.fd_name_key));
            if (fname.empty()) fname = "<field>";
            std::string ftype_name = resolve_type_name(img, meta_src, uf_src, cfg, ftype_idx);

            uint32_t raw_off = 0;
            if (has_foff && meta_src.read_val((uint64_t)cfg.meta_foff_val_base + ((uint64_t)foff_start + f) * 4ULL, raw_off)) {
                if ((raw_off & 0x01000000U) == 0) {
                    fprintf(cs_file, "\t%s %s; // 0x%X\n", ftype_name.c_str(), fname.c_str(), raw_off);
                } else {
                    fprintf(cs_file, "\tstatic %s %s; // 0x0\n", ftype_name.c_str(), fname.c_str());
                }
            } else {
                fprintf(cs_file, "\t%s %s; // 0x0\n", ftype_name.c_str(), fname.c_str());
            }
            stats.fields++;
        }

        for (uint16_t m = 0; m < m_count; m++) {
            int64_t m_idx = (int64_t)m_start + m;
            if (m_idx < 0 || m_idx >= (int64_t)cfg.total_methods) break;

            uint64_t m_pos = (uint64_t)cfg.meta_methoddef_base + (uint64_t)m_idx * cfg.meta_methoddef_stride;
            if (!meta_src.read_at(m_pos, md_buf, cfg.meta_methoddef_stride)) continue;

            uint64_t raw_mname = 0;
            uint16_t raw_mflags = 0;
            memcpy(&raw_mname, md_buf + cfg.md_name_off, 8);
            memcpy(&raw_mflags, md_buf + cfg.md_flags_off, 2);

            std::string mname = decode_mhy_string(meta_src, cfg, apply_op64(raw_mname, cfg.md_name_op, cfg.md_name_key));
            if (mname.empty()) mname = "<method>";

            uint16_t mflags = (uint16_t)(raw_mflags + cfg.md_flags_add);
            uint8_t p_count = (uint8_t)(md_buf[cfg.md_pcount_off] - cfg.md_pcount_sub);

            uint64_t rva = resolve_rva_from_uf(img, uf_src, cfg, (uint32_t)m_idx);
            uint64_t va = (rva > 0) ? ((uint64_t)img.base + rva) : 0;

            fprintf(cs_file, "\t// RVA: 0x%llX Offset: 0x%llX VA: 0x%llX\n",
                    (unsigned long long)rva, (unsigned long long)rva, (unsigned long long)va);

            const char *access = method_access_str(mflags);
            const char *static_kw = (mflags & 0x0010U) ? " static" : "";
            const char *virt_kw = ((mflags & 0x0040U) && !(mflags & 0x0010U)) ? " virtual" : "";

            fprintf(cs_file, "\t%s%s%s void %s(", access, static_kw, virt_kw, mname.c_str());
            for (uint8_t p = 0; p < p_count; p++) {
                fprintf(cs_file, "%svar arg%u", p > 0 ? ", " : "", p);
            }
            fputs(") { }\n", cs_file);

            stats.methods++;
            if (rva > 0) {
                stats.methods_with_rva++;
                if (!first_json) fputs(",\n", json_file);
                first_json = false;

                std::string full_name = cns.empty() ? (cname + "$$" + mname) : (cns + "." + cname + "$$" + mname);
                fprintf(json_file, "    {\"Address\": %llu, \"Name\": ", (unsigned long long)rva);
                write_json_escaped(json_file, full_name.c_str());
                fputs(", \"Signature\": ", json_file);
                write_json_escaped(json_file, mname.c_str());
                fputs("}", json_file);
            }
        }

        fputs("}\n", cs_file);
    }

    fputs("\n  ]\n}\n", json_file);
    if (progress_cb) progress_cb("Đang nén ZIP...", 1.0f);
    return true;
}
