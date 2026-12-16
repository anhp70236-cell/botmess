#include "mhy_dumper.hpp"
#include "zip_writer.hpp"

#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <string>

namespace {

// Verified constants for com.HoYoverse.Planet v1.0.0 (MHY\x01)
constexpr uint32_t MHY_MAGIC                  = 0x0159484DU; // "MHY\x01"
constexpr uintptr_t RVA_GLOBAL_METADATA_PTR = 0x1671C1B0ULL;
constexpr uintptr_t RVA_METHOD_POINTERS     = 0x14C26270ULL;
constexpr uintptr_t RVA_TYPE_PTRS           = 0x15280430ULL;

constexpr uint32_t META_STRING_BASE         = 0x0070F3D4U;
constexpr uint32_t META_TYPEDEF_BASE        = 0x02B6C438U;
constexpr uint32_t META_TYPEDEF_STRIDE      = 0x5CU;
constexpr uint32_t META_TYPEDEF_COUNT       = 0xED28U; // 60,712
constexpr uint32_t META_METHODDEF_BASE      = 0x01B4A578U;
constexpr uint32_t META_METHODDEF_STRIDE    = 0x20U;
constexpr uint32_t META_METHODDEF_COUNT     = 0x810F6U; // 528,630
constexpr uint32_t META_FIELDDEF_BASE       = 0x03F047CCU;
constexpr uint32_t META_FIELDDEF_STRIDE     = 0x0CU;
constexpr uint32_t META_FIELDDEF_COUNT      = 242953U;
constexpr uint32_t META_TYPE_MAP_BASE       = 0x03569C2CU;
constexpr uint32_t META_FOFF_HDR_BASE       = 0x002BC130U;
constexpr uint32_t META_FOFF_VAL_BASE       = 0x035A5220U;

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

bool open_metadata_source(const ImageRange &img, const char *bundle_path, DataSource &src, FILE *log_file) {
    uintptr_t meta_ptr = 0;
    if (safe_read_val(img.base + RVA_GLOBAL_METADATA_PTR, meta_ptr) && meta_ptr >= 0x10000ULL) {
        uint32_t magic = 0;
        if (safe_read_val(meta_ptr, magic) && magic == MHY_MAGIC) {
            src.ram_base = meta_ptr;
            if (log_file) fprintf(log_file, "[MHY] Using s_GlobalMetadata in RAM at 0x%llX\n", (unsigned long long)meta_ptr);
            return true;
        }
    }
    if (bundle_path && bundle_path[0]) {
        std::string meta_path = std::string(bundle_path) + "/Data/Managed/Metadata/global-metadata.dat";
        FILE *f = fopen(meta_path.c_str(), "rb");
        if (f) {
            fseeko(f, 0, SEEK_END);
            off_t sz = ftello(f);
            fseeko(f, 0, SEEK_SET);
            uint32_t magic = 0;
            if (sz > 0x4000000 && fread(&magic, 4, 1, f) == 1 && magic == MHY_MAGIC) {
                src.file = f;
                src.file_size = (size_t)sz;
                if (log_file) fprintf(log_file, "[MHY] Using global-metadata.dat from disk (%zu bytes)\n", src.file_size);
                return true;
            }
            fclose(f);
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
            if (sz > 0x14C26270LL) {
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

std::string decode_mhy_string(const DataSource &meta, uint64_t idx) {
    if ((int32_t)idx == -1) return "";
    if ((idx >> 63) != 0) return "";
    uint32_t len = (uint32_t)((idx >> 24) & 0xFFU);
    if (len == 0) return "";
    uint32_t off = (uint32_t)(idx & 0xFFFFFFU);
    uint64_t base_off = (uint64_t)META_STRING_BASE + off;
    uint32_t nq = (len + 7U) >> 3;
    if (nq > 32U) return "";

    uint64_t ciphers[32];
    if (!meta.read_at(base_off, ciphers, (size_t)nq * 8)) return "";

    uint64_t mul = 0xB649D09583C2C9E8ULL;
    uint32_t w11 = (uint32_t)((idx >> 32) ^ idx);
    uint64_t key = (uint64_t)w11 * mul + 0x40B420DB35C2A722ULL;

    char out[260];
    for (uint32_t j = 0; j < nq; j++) {
        uint64_t plain = ciphers[j] ^ key;
        memcpy(out + j * 8, &plain, 8);
        w11 = (uint32_t)(w11 + 0x20DB1B71U);
        key = (uint64_t)w11 * mul + 0x5BF84ED4569DC293ULL;
    }
    out[len] = '\0';
    return std::string(out, len);
}

uint64_t resolve_rva_from_uf(const ImageRange &img, const DataSource &uf_src, uint32_t method_idx) {
    uint64_t raw = 0;
    if (!uf_src.read_val((uint64_t)RVA_METHOD_POINTERS + (uint64_t)method_idx * 8ULL, raw)) {
        return 0;
    }
    if (raw == 0) return 0;

    if (uf_src.file != nullptr) {
        // On-disk Mach-O chained fixups: top bit set indicates bind/non-rebase, otherwise low 32 bits = RVA
        if ((raw & 0x8000000000000000ULL) != 0) return 0;
        uint64_t rva = raw & 0xFFFFFFFFULL;
        return (rva < 0x142C4000ULL) ? rva : 0;
    }

    // In-RAM Mach-O: handle normal pointers, PAC-tagged pointers, and chained offsets
    if (raw >= img.text_start && raw < img.text_end) {
        return raw - img.base;
    }
    uintptr_t pac_clean = (uintptr_t)(raw & 0x0000007FFFFFFFFFULL);
    if (pac_clean >= img.text_start && pac_clean < img.text_end) {
        return pac_clean - img.base;
    }
    uint64_t low32 = raw & 0xFFFFFFFFULL;
    if (low32 > 0x4000ULL && low32 < 0x142C4000ULL) {
        return low32;
    }
    return 0;
}

std::string get_typedef_name_only(const DataSource &meta, uint32_t td_idx) {
    if (td_idx >= META_TYPEDEF_COUNT) return "object";
    uint64_t td_pos = (uint64_t)META_TYPEDEF_BASE + (uint64_t)td_idx * META_TYPEDEF_STRIDE;
    uint64_t raw_name = 0;
    if (!meta.read_val(td_pos + 0x34, raw_name)) return "object";
    std::string s = decode_mhy_string(meta, raw_name ^ 0x563163375DFFD1E2ULL);
    return s.empty() ? "object" : s;
}

std::string resolve_type_name(const ImageRange &img, const DataSource &meta, const DataSource &uf_src, uint32_t type_idx) {
    if (type_idx >= 256095U) return "var";
    uint64_t raw_tp = 0;
    if (!uf_src.read_val((uint64_t)RVA_TYPE_PTRS + (uint64_t)type_idx * 8ULL, raw_tp) || raw_tp == 0) {
        return "var";
    }

    uint64_t tp_off = 0;
    if (uf_src.file != nullptr) {
        tp_off = raw_tp & 0xFFFFFFFFULL;
    } else {
        uintptr_t clean = (uintptr_t)(raw_tp & 0x0000007FFFFFFFFFULL);
        tp_off = (clean >= img.base) ? (clean - img.base) : (raw_tp & 0xFFFFFFFFULL);
    }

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
        case 0x18: return "IntPtr";
        case 0x19: return "UIntPtr";
        case 0x1C: return "object";
        case 0x11:
        case 0x12: {
            uint32_t td_idx = (uint32_t)(data & 0xFFFFFFFFULL);
            return get_typedef_name_only(meta, td_idx);
        }
        case 0x15: return "GenericInst";
        case 0x1D: return "Array";
        case 0x14: return "ArrayND";
        case 0x13: return "T";
        case 0x1E: return "TM";
        default: return "var";
    }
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

} // namespace

bool is_mhy_petit_planet(const ImageRange &img, const char *bundle_path) {
    DataSource meta;
    if (!open_metadata_source(img, bundle_path, meta, nullptr)) return false;
    // Check that UnityFramework has Petit Planet's signature metadata offset check (not exported il2cpp_domain_get)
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

    DataSource meta_src;
    if (!open_metadata_source(img, bundle_path, meta_src, log_file)) {
        if (log_file) fprintf(log_file, "[ERROR] Failed to open MHY01 metadata source.\n");
        return false;
    }

    DataSource uf_src;
    if (!open_binary_source(img, uf_src, log_file)) {
        if (log_file) fprintf(log_file, "[ERROR] Failed to open UnityFramework binary source.\n");
        return false;
    }

    fprintf(sum_file, "Mode: Petit Planet (MHY01 Direct Memory/Binary Decoder - Zero-Call Safe)\n");
    fprintf(sum_file, "Image: %s\n", img.name);
    fprintf(sum_file, "Base: 0x%llX | Slide: 0x%llX\n", (unsigned long long)img.base, (unsigned long long)img.slide);
    fprintf(sum_file, "Text: 0x%llX - 0x%llX\n", (unsigned long long)img.text_start, (unsigned long long)img.text_end);

    fputs("{\n  \"ScriptMethod\": [\n", json_file);
    bool first_json = true;

    uint8_t td_buf[META_TYPEDEF_STRIDE];
    uint8_t fd_buf[META_FIELDDEF_STRIDE];
    uint8_t md_buf[META_METHODDEF_STRIDE];

    for (uint32_t i = 0; i < META_TYPEDEF_COUNT; i++) {
        if ((i % 1000) == 0 && progress_cb) {
            char msg[128];
            float pct = (float)i / (float)META_TYPEDEF_COUNT;
            snprintf(msg, sizeof(msg), "Đang dump: %u / %u classes (%.0f%%)...", i, META_TYPEDEF_COUNT, pct * 100.0f);
            progress_cb(msg, pct);
            usleep(100);
        }

        uint64_t td_pos = (uint64_t)META_TYPEDEF_BASE + (uint64_t)i * META_TYPEDEF_STRIDE;
        if (!meta_src.read_at(td_pos, td_buf, sizeof(td_buf))) continue;

        uint64_t raw_name = 0, raw_ns = 0;
        memcpy(&raw_name, td_buf + 0x34, 8);
        memcpy(&raw_ns, td_buf + 0x14, 8);

        std::string cname = decode_mhy_string(meta_src, raw_name ^ 0x563163375DFFD1E2ULL);
        std::string cns = decode_mhy_string(meta_src, raw_ns + 0xB073F26788798A5FULL);
        if (cname.empty()) cname = "<Unnamed>";

        uint32_t raw_parent = 0, raw_mstart = 0, raw_fstart = 0, td_flags = 0;
        uint16_t raw_mcount = 0, raw_fcount = 0;
        memcpy(&raw_parent, td_buf + 0x20, 4);
        memcpy(&raw_mstart, td_buf + 0x24, 4);
        memcpy(&raw_fstart, td_buf + 0x28, 4);
        memcpy(&raw_fcount, td_buf + 0x48, 2);
        memcpy(&raw_mcount, td_buf + 0x4A, 2);
        memcpy(&td_flags, td_buf + 0x58, 4);

        int32_t parent_type_idx = (int32_t)(raw_parent + 0x92D4EEA4U);
        int32_t m_start = (int32_t)(raw_mstart + 0xF06F989FU);
        int32_t f_start = (int32_t)(raw_fstart ^ 0x24CB624DU);
        uint16_t m_count = (uint16_t)(raw_mcount ^ 0x2B5CU);
        uint16_t f_count = (uint16_t)(raw_fcount + 0x17E9U);

        std::string parent_name;
        if (parent_type_idx >= 0) {
            parent_name = resolve_type_name(img, meta_src, uf_src, (uint32_t)parent_type_idx);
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

        // Field offset table header lookup
        uint32_t w24 = 0, foff_start = 0;
        bool has_foff = false;
        if (f_count > 0 &&
            meta_src.read_val((uint64_t)META_TYPE_MAP_BASE + (uint64_t)i * 4ULL, w24) &&
            meta_src.read_val((uint64_t)META_FOFF_HDR_BASE + (uint64_t)w24 * 0x0CULL + 8ULL, foff_start)) {
            has_foff = true;
        }

        // Fields
        for (uint16_t f = 0; f < f_count; f++) {
            int64_t f_idx = (int64_t)f_start + f;
            if (f_idx < 0 || f_idx >= (int64_t)META_FIELDDEF_COUNT) break;

            uint64_t f_pos = (uint64_t)META_FIELDDEF_BASE + (uint64_t)f_idx * META_FIELDDEF_STRIDE;
            if (!meta_src.read_at(f_pos, fd_buf, sizeof(fd_buf))) continue;

            uint32_t raw_ftype = 0;
            uint64_t raw_fname = 0;
            memcpy(&raw_ftype, fd_buf + 0x00, 4);
            memcpy(&raw_fname, fd_buf + 0x04, 8);

            uint32_t ftype_idx = raw_ftype ^ 0x005EFA60U;
            std::string fname = decode_mhy_string(meta_src, raw_fname ^ 0x74D41E6045AA7CD7ULL);
            if (fname.empty()) fname = "<field>";
            std::string ftype_name = resolve_type_name(img, meta_src, uf_src, ftype_idx);

            uint32_t raw_off = 0;
            if (has_foff && meta_src.read_val((uint64_t)META_FOFF_VAL_BASE + ((uint64_t)foff_start + f) * 4ULL, raw_off)) {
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

        // Methods
        for (uint16_t m = 0; m < m_count; m++) {
            int64_t m_idx = (int64_t)m_start + m;
            if (m_idx < 0 || m_idx >= (int64_t)META_METHODDEF_COUNT) break;

            uint64_t m_pos = (uint64_t)META_METHODDEF_BASE + (uint64_t)m_idx * META_METHODDEF_STRIDE;
            if (!meta_src.read_at(m_pos, md_buf, sizeof(md_buf))) continue;

            uint64_t raw_mname = 0;
            uint16_t raw_mflags = 0;
            memcpy(&raw_mname, md_buf + 0x0C, 8);
            memcpy(&raw_mflags, md_buf + 0x1A, 2);

            std::string mname = decode_mhy_string(meta_src, raw_mname + 0xC66057D1DA09C21EULL);
            if (mname.empty()) mname = "<method>";

            uint16_t mflags = (uint16_t)(raw_mflags - 0x30F1U);
            uint8_t p_count = (uint8_t)(md_buf[0x1E] - 0x15U);

            uint64_t rva = resolve_rva_from_uf(img, uf_src, (uint32_t)m_idx);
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
