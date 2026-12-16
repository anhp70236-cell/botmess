#include "mhy_scanner.hpp"

#include <mach-o/loader.h>
#include <stdlib.h>
#include <string.h>
#include <vector>

namespace {

inline int rd(uint32_t ins) { return (int)(ins & 0x1FU); }
inline int rn(uint32_t ins) { return (int)((ins >> 5) & 0x1FU); }
inline int rm(uint32_t ins) { return (int)((ins >> 16) & 0x1FU); }
inline int ra(uint32_t ins) { return (int)((ins >> 10) & 0x1FU); }

inline uint32_t branch_target(uint32_t ins, uint32_t pc) {
    int32_t imm26 = (int32_t)(ins & 0x03FFFFFFU);
    if (imm26 & 0x02000000) imm26 |= (int32_t)0xFC000000U;
    return (uint32_t)((int64_t)pc + ((int64_t)imm26 << 2));
}

struct StreamingTextReader {
    uintptr_t base = 0;
    uint32_t text_rva = 0;
    uint32_t text_size = 0;
    uint32_t cstr_rva = 0;
    uint32_t cstr_size = 0;
    uint32_t text_seg_end = 0;

    bool init(const ImageRange &img) {
        struct mach_header_64 hdr;
        if (!safe_read_val(img.base, hdr) || hdr.magic != MH_MAGIC_64) return false;
        base = img.base;

        std::vector<uint8_t> cmds(hdr.sizeofcmds);
        if (!safe_read(img.base + sizeof(hdr), cmds.data(), cmds.size())) return false;

        const uint8_t *p = cmds.data();
        for (uint32_t i = 0; i < hdr.ncmds; i++) {
            const struct load_command *lc = (const struct load_command *)p;
            if (lc->cmd == LC_SEGMENT_64) {
                const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
                if (strcmp(seg->segname, "__TEXT") == 0) {
                    text_seg_end = (uint32_t)seg->vmsize;
                    const struct section_64 *sect = (const struct section_64 *)(seg + 1);
                    for (uint32_t s = 0; s < seg->nsects; s++) {
                        if (strcmp(sect[s].sectname, "__text") == 0) {
                            text_rva = (uint32_t)(sect[s].addr - seg->vmaddr);
                            text_size = (uint32_t)sect[s].size;
                        } else if (strcmp(sect[s].sectname, "__cstring") == 0) {
                            cstr_rva = (uint32_t)(sect[s].addr - seg->vmaddr);
                            cstr_size = (uint32_t)sect[s].size;
                        }
                    }
                    break;
                }
            }
            p += lc->cmdsize;
        }
        return text_size > 0 && cstr_size > 0;
    }

    uint32_t u32(uint32_t rva) const {
        uint32_t val = 0;
        safe_read_val(base + rva, val);
        return val;
    }

    bool read_window(uint32_t rva, void *out, size_t sz) const {
        return safe_read(base + rva, out, sz);
    }
};

struct RegTracker {
    uint64_t X[32];
    bool Has[32];
    const StreamingTextReader *tr = nullptr;

    RegTracker(const StreamingTextReader *r = nullptr) : tr(r) {
        memset(X, 0, sizeof(X));
        memset(Has, 0, sizeof(Has));
    }

    void step(uint32_t ins, uint32_t pc) {
        if ((ins & 0x9F000000U) == 0x90000000U) {
            // ADRP
            int r = rd(ins);
            int64_t imm = (int64_t)((((ins >> 5) & 0x7FFFFU) << 2) | ((ins >> 29) & 3U));
            if (imm & 0x100000LL) imm |= ~0x1FFFFFLL;
            X[r] = (uint64_t)((int64_t)(pc & ~0xFFFU) + (imm << 12));
            Has[r] = true;
        } else if ((ins & 0xFF000000U) == 0x91000000U) {
            // ADD Xd, Xn, #imm12{, lsl #12}
            int d = rd(ins), n = rn(ins);
            uint64_t imm = ((ins >> 10) & 0xFFFU) << (((ins >> 22) & 3U) == 1U ? 12 : 0);
            if (d != 31 && n != 31 && Has[n]) {
                X[d] = X[n] + imm;
                Has[d] = true;
            } else if (d != 31) {
                Has[d] = false;
            }
        } else if ((ins & 0x7F800000U) == 0x52800000U) {
            // MOVZ
            int d = rd(ins);
            uint32_t hw = (ins >> 21) & 3U;
            X[d] = (uint64_t)((ins >> 5) & 0xFFFFU) << (hw * 16U);
            Has[d] = true;
        } else if ((ins & 0x7F800000U) == 0x12800000U) {
            // MOVN
            int d = rd(ins);
            uint32_t hw = (ins >> 21) & 3U;
            uint64_t v = ~((uint64_t)((ins >> 5) & 0xFFFFU) << (hw * 16U));
            if ((ins & 0x80000000U) == 0) v &= 0xFFFFFFFFULL;
            X[d] = v;
            Has[d] = true;
        } else if ((ins & 0x7F800000U) == 0x72800000U) {
            // MOVK
            int d = rd(ins);
            uint32_t hw = (ins >> 21) & 3U;
            uint64_t imm = (uint64_t)((ins >> 5) & 0xFFFFU) << (hw * 16U);
            X[d] = (X[d] & ~(0xFFFFULL << (hw * 16U))) | imm;
            if ((ins & 0x80000000U) == 0) X[d] &= 0xFFFFFFFFULL;
            Has[d] = true;
        } else if ((ins & 0x7FE0FFE0U) == 0x2A0003E0U) {
            // MOV reg
            int d = rd(ins), m = rm(ins);
            if (m == 31) {
                X[d] = 0;
                Has[d] = true;
            } else {
                X[d] = X[m];
                Has[d] = Has[m];
            }
        } else if ((ins & 0xFF000000U) == 0x58000000U && tr) {
            // LDR Xt, label (literal pool)
            int d = rd(ins);
            int32_t imm19 = (int32_t)((ins >> 5) & 0x7FFFFU);
            if (imm19 & 0x40000) imm19 |= (int32_t)0xFFF80000U;
            uint32_t target = (uint32_t)((int64_t)pc + ((int64_t)imm19 << 2));
            uint64_t val = 0;
            if (target < tr->text_seg_end && safe_read_val(tr->base + target, val)) {
                X[d] = val;
                Has[d] = true;
            }
        } else if ((ins & 0xFFC00000U) == 0xF9400000U && tr) {
            // LDR Xt, [Xn, #imm] — resolve if Xn+imm points to __TEXT rodata/const pool
            int d = rd(ins), n = rn(ins);
            uint32_t imm = ((ins >> 10) & 0xFFFU) << 3;
            if (n != 31 && Has[n]) {
                uint64_t ea = X[n] + imm;
                if (ea >= tr->text_rva + tr->text_size && ea + 8 <= tr->text_seg_end) {
                    uint64_t val = 0;
                    if (safe_read_val(tr->base + (uintptr_t)ea, val)) {
                        X[d] = val;
                        Has[d] = true;
                    }
                }
            }
        }
    }
};

uint32_t find_cstring_rva(const StreamingTextReader &tr, const char *needle) {
    size_t nlen = strlen(needle) + 1;
    const size_t CHUNK = 65536;
    std::vector<uint8_t> buf(CHUNK + nlen);
    for (uint32_t off = 0; off < tr.cstr_size; off += (uint32_t)CHUNK) {
        size_t to_read = CHUNK + nlen;
        if (off + to_read > tr.cstr_size) to_read = tr.cstr_size - off;
        if (to_read < nlen) break;
        if (!tr.read_window(tr.cstr_rva + off, buf.data(), to_read)) continue;
        for (size_t i = 0; i + nlen <= to_read; i++) {
            if (memcmp(buf.data() + i, needle, nlen) == 0) {
                return tr.cstr_rva + off + (uint32_t)i;
            }
        }
    }
    return 0;
}

bool decode_arith_op(uint32_t ins, bool &is_64, MhyOp &op) {
    is_64 = (ins & 0x80000000U) != 0;
    uint32_t masked = ins & 0x7FE0FC00U;
    if (masked == 0x4A000000U) { op = MhyOp::EOR; return true; }
    if (masked == 0x0B000000U) { op = MhyOp::ADD; return true; }
    if (masked == 0x4B000000U) { op = MhyOp::SUB; return true; }
    return false;
}

struct AllocCandidate {
    uint64_t count;
    uint64_t elem_size;
    uintptr_t store_rva;
};

} // namespace

void init_default_petit_planet_v1_config(MhyConfig &cfg) {
    memset(&cfg, 0, sizeof(cfg));
    cfg.discovered = false;

    cfg.rva_global_metadata_ptr = 0x1671C1B0ULL;
    cfg.rva_typedef_table       = 0x1671C1D8ULL;
    cfg.rva_type_table          = 0x1671C1B8ULL;
    cfg.rva_method_pointers     = 0x14C26270ULL;
    cfg.rva_type_ptrs           = 0x15280430ULL;

    cfg.total_typedefs          = 0xED28U;
    cfg.total_methods           = 0x810F6U;
    cfg.total_fields            = 242953U;

    cfg.meta_string_base        = 0x0070F3D4U;
    cfg.str_mul                 = 0xB649D09583C2C9E8ULL;
    cfg.str_init_add            = 0x40B420DB35C2A722ULL;
    cfg.str_step_w              = 0x20DB1B71U;
    cfg.str_step_add            = 0x5BF84ED4569DC293ULL;

    cfg.meta_typedef_base       = 0x02B6C438U;
    cfg.meta_typedef_stride     = 0x5CU;

    cfg.td_name_off             = 0x34U;
    cfg.td_name_op              = MhyOp::EOR;
    cfg.td_name_key             = 0x563163375DFFD1E2ULL;

    cfg.td_ns_off               = 0x14U;
    cfg.td_ns_op                = MhyOp::ADD;
    cfg.td_ns_key               = 0xB073F26788798A5FULL;

    cfg.td_parent_off           = 0x20U;
    cfg.td_parent_op            = MhyOp::ADD;
    cfg.td_parent_key           = 0x92D4EEA4U;

    cfg.td_mstart_off           = 0x24U;
    cfg.td_mstart_op            = MhyOp::ADD;
    cfg.td_mstart_key           = 0xF06F989FU;

    cfg.td_fstart_off           = 0x28U;
    cfg.td_fstart_op            = MhyOp::EOR;
    cfg.td_fstart_key           = 0x24CB624DU;

    cfg.td_fcount_off           = 0x48U;
    cfg.td_fcount_op            = MhyOp::ADD;
    cfg.td_fcount_key           = 0x17E9U;

    cfg.td_mcount_off           = 0x4AU;
    cfg.td_mcount_op            = MhyOp::EOR;
    cfg.td_mcount_key           = 0x2B5CU;

    cfg.td_flags_off            = 0x58U;

    cfg.meta_methoddef_base     = 0x01B4A578U;
    cfg.meta_methoddef_stride   = 0x20U;
    cfg.md_name_off             = 0x0CU;
    cfg.md_name_op              = MhyOp::ADD;
    cfg.md_name_key             = 0xC66057D1DA09C21EULL;
    cfg.md_flags_off            = 0x1AU;
    cfg.md_flags_add            = (uint16_t)(0x10000 - 0x30F1);
    cfg.md_pcount_off           = 0x1EU;
    cfg.md_pcount_sub           = 0x15U;

    cfg.meta_fielddef_base      = 0x03F047CCU;
    cfg.meta_fielddef_stride    = 0x0CU;
    cfg.fd_type_off             = 0x00U;
    cfg.fd_type_op              = MhyOp::EOR;
    cfg.fd_type_key             = 0x005EFA60U;
    cfg.fd_name_off             = 0x04U;
    cfg.fd_name_op              = MhyOp::EOR;
    cfg.fd_name_key             = 0x74D41E6045AA7CD7ULL;

    cfg.meta_type_map_base      = 0x03569C2CU;
    cfg.meta_foff_hdr_base      = 0x002BC130U;
    cfg.meta_foff_val_base      = 0x035A5220U;
}

bool discover_mhy_config(const ImageRange &img, MhyConfig &cfg, FILE *log_file) {
    init_default_petit_planet_v1_config(cfg);

    StreamingTextReader tr;
    if (!tr.init(img)) {
        if (log_file) fprintf(log_file, "[SCAN] Failed to inspect Mach-O __TEXT in RAM.\n");
        return false;
    }

    uint32_t str_off = find_cstring_rva(tr, "global-metadata.dat");
    if (str_off == 0) {
        if (log_file) fprintf(log_file, "[SCAN] 'global-metadata.dat' not found in __cstring.\n");
        return false;
    }
    if (log_file) fprintf(log_file, "[SCAN] 'global-metadata.dat' at RVA 0x%X\n", str_off);

    uint32_t text_start = tr.text_rva;
    uint32_t text_end = tr.text_rva + tr.text_size;
    uint64_t str_page = (uint64_t)(str_off & ~0xFFFU);
    uint32_t str_page_off = str_off & 0xFFFU;

    // Pass 1: Stream entire __text in 256 KB windows to find MetadataCache::Initialize & GetMethodInfo
    const uint32_t WIN = 262144;
    std::vector<uint32_t> code_buf(WIN / 4 + 128);

    uint32_t init_pc = 0;
    uint32_t get_mi_pc = 0;

    for (uint32_t base_rva = text_start; base_rva < text_end; base_rva += WIN) {
        uint32_t bytes = WIN + 512;
        if (base_rva + bytes > text_end) bytes = text_end - base_rva;
        if (bytes < 16) break;
        if (!tr.read_window(base_rva, code_buf.data(), bytes)) continue;

        uint32_t n_ins = (bytes / 4) - 4;
        for (uint32_t idx = 0; idx < n_ins; idx++) {
            uint32_t pc = base_rva + idx * 4;
            uint32_t ins = code_buf[idx];

            if (init_pc == 0 && (ins & 0x9F000000U) == 0x90000000U) {
                RegTracker rt;
                rt.step(ins, pc);
                int r = rd(ins);
                if (rt.X[r] == str_page) {
                    for (uint32_t k = 1; k <= 4; k++) {
                        uint32_t ins2 = code_buf[idx + k];
                        if ((ins2 & 0xFF800000U) == 0x91000000U &&
                            (uint32_t)rn(ins2) == (uint32_t)r &&
                            ((ins2 >> 10) & 0xFFFU) == str_page_off) {
                            init_pc = pc;
                            break;
                        }
                    }
                }
            }

            if (get_mi_pc == 0 && idx + 48 < n_ins &&
                ins == 0x52800020U &&
                code_buf[idx + 1] == 0x52800801U &&
                code_buf[idx + 2] == 0x52800002U) {
                RegTracker rt(&tr);
                bool got_mp = false, got_md_base = false;
                for (uint32_t k = 3; k < 72 && idx + k < n_ins; k++) {
                    uint32_t i2 = code_buf[idx + k];
                    rt.step(i2, pc + k * 4);
                    if (!got_md_base && (i2 & 0xFFE0FC00U) == 0x8B000000U) {
                        int r_m = rm(i2);
                        if (rt.Has[r_m] && rt.X[r_m] > 0x100000ULL && rt.X[r_m] < 0x10000000ULL) {
                            cfg.meta_methoddef_base = (uint32_t)rt.X[r_m];
                            got_md_base = true;
                        }
                    }
                    if (!got_mp && ((i2 & 0xFFE0FC00U) == 0xB860C800U || (i2 & 0xFFE0FC00U) == 0xF860D800U)) {
                        int r_n = rn(i2);
                        if (rt.Has[r_n] && rt.X[r_n] > 0x10000000ULL && rt.X[r_n] < 0x30000000ULL) {
                            cfg.rva_method_pointers = (uintptr_t)rt.X[r_n];
                            got_mp = true;
                        }
                    }
                }
                if (got_mp && got_md_base) {
                    get_mi_pc = (pc > 0x1C) ? (pc - 0x1C) : pc;
                }
            }
        }
    }

    if (init_pc == 0) {
        if (log_file) fprintf(log_file, "[SCAN] MetadataCache::Initialize xref not found.\n");
        return false;
    }

    // Pass 2: Extract s_GlobalMetadata and all calloc tables from MetadataCache::Initialize
    std::vector<AllocCandidate> allocs;
    {
        RegTracker rt(&tr);
        bool saw_load_meta_bl = false;
        bool got_meta_ptr = false;
        AllocCandidate pending = {0, 0, 0};
        bool has_pending = false;

        for (uint32_t pc = init_pc; pc < init_pc + 0x260 && pc < text_end; pc += 4) {
            uint32_t ins = tr.u32(pc);
            rt.step(ins, pc);
            if ((ins & 0xFC000000U) == 0x94000000U) {
                if (!saw_load_meta_bl) {
                    saw_load_meta_bl = true;
                } else if (rt.Has[1] && (rt.X[1] == 0x18 || rt.X[1] == 8) && rt.Has[0] && rt.X[0] > 10 && rt.X[0] < 0x10000000ULL) {
                    pending = {rt.X[0], rt.X[1], 0};
                    has_pending = true;
                }
            }
            if ((ins & 0xFFC00000U) == 0xF9000000U) {
                int r_base = rn(ins);
                uint32_t imm = ((ins >> 10) & 0xFFFU) << 3;
                if (rt.Has[r_base]) {
                    uint64_t addr = rt.X[r_base] + imm;
                    if (saw_load_meta_bl && !got_meta_ptr && rd(ins) == 0) {
                        cfg.rva_global_metadata_ptr = (uintptr_t)addr;
                        got_meta_ptr = true;
                    } else if (has_pending) {
                        pending.store_rva = (uintptr_t)addr;
                        allocs.push_back(pending);
                        has_pending = false;
                        if (log_file) {
                            fprintf(log_file, "[SCAN] Init Alloc #%zu: count=%llu (0x%llX), elem=0x%llX, rva=0x%llX\n",
                                    allocs.size(),
                                    (unsigned long long)pending.count,
                                    (unsigned long long)pending.count,
                                    (unsigned long long)pending.elem_size,
                                    (unsigned long long)pending.store_rva);
                        }
                    }
                }
            }
        }
    }

    if (allocs.size() >= 4) {
        cfg.total_typedefs = (uint32_t)allocs[2].count;
        cfg.rva_typedef_table = allocs[2].store_rva;
        cfg.total_methods = (uint32_t)allocs[3].count;
        cfg.rva_type_table = allocs[3].store_rva;
    }

    // Pass 3: Find GetTypeInfoFromTypeDefinitionIndex across a wide IL2CPP VM window around init_pc
    // Search by: loads s_GlobalMetadata AND contains MOV W?, #0x5C (or stride 0x48..0x70) AND 2 string BLs
    uint32_t vm_start = (init_pc > 0x40000U) ? (init_pc - 0x40000U) : text_start;
    if (vm_start < text_start) vm_start = text_start;
    uint32_t vm_end = init_pc + 0x200000U;
    if (vm_end > text_end) vm_end = text_end;
    std::vector<uint32_t> vm((vm_end - vm_start) / 4);
    if (!tr.read_window(vm_start, vm.data(), vm.size() * 4)) {
        if (log_file) fprintf(log_file, "[SCAN] Failed reading VM window.\n");
        return false;
    }
    auto vm_u32 = [&](uint32_t rva) -> uint32_t {
        if (rva < vm_start || rva + 4 > vm_end) return tr.u32(rva);
        return vm[(rva - vm_start) / 4];
    };

    // Find candidate TypeDef table loader functions (try any alloc store_rva from MetadataCache::Initialize)
    uint32_t get_td_pc = 0;
    uint32_t get_str_pc = 0;

    for (uint32_t pc = vm_start; pc + 0x280 < vm_end && get_td_pc == 0; pc += 4) {
        uint32_t ins = vm_u32(pc);
        if ((ins & 0x9F000000U) != 0x90000000U) continue;

        RegTracker r0(&tr);
        r0.step(ins, pc);
        uint32_t i2 = vm_u32(pc + 4);
        if ((i2 & 0xFFC00000U) != 0xF9400000U || rn(i2) != rd(ins)) continue;
        uint64_t loaded_rva = r0.X[rd(ins)] + (((i2 >> 10) & 0xFFFU) << 3);

        // Check if loaded_rva is one of our MetadataCache::Initialize pointer tables
        int matched_alloc = -1;
        for (size_t a = 1; a < allocs.size(); a++) {
            if (allocs[a].elem_size == 8 && allocs[a].store_rva == loaded_rva) {
                matched_alloc = (int)a;
                break;
            }
        }
        if (matched_alloc < 0) continue;

        // Check if within +0x180 bytes there is a TypeDef stride MOV W?, #0x50..0x70 (typically 0x5C)
        bool has_stride = false;
        uint32_t detected_stride = 0x5CU;
        for (uint32_t k = 8; k < 0x180; k += 4) {
            uint32_t ik = vm_u32(pc + k);
            if ((ik & 0x7FE00000U) == 0x52800000U) {
                uint32_t imm = (ik >> 5) & 0xFFFFU;
                if (imm >= 0x48U && imm <= 0x70U && (imm % 4U) == 0) {
                    // Check if SMADDL follows shortly
                    for (uint32_t m = k + 4; m <= k + 16 && m < 0x1A0; m += 4) {
                        if ((vm_u32(pc + m) & 0xFFE08000U) == 0x9B200000U) {
                            has_stride = true;
                            detected_stride = imm;
                            break;
                        }
                    }
                    if (has_stride) break;
                }
            }
        }
        if (!has_stride) continue;

        // Confirm it has >= 2 BLs with 64-bit arithmetic keys (name & namespace)
        RegTracker rt(&tr);
        int str_bls = 0;
        uint32_t cand_str_pc = 0;
        for (uint32_t k = 0; k < 0x580 && pc + k < vm_end; k += 4) {
            uint32_t ik = vm_u32(pc + k);
            rt.step(ik, pc + k);
            if ((ik & 0xFC000000U) == 0x94000000U && k >= 12) {
                for (uint32_t b = 4; b <= 12; b += 4) {
                    uint32_t p = vm_u32(pc + k - b);
                    bool is_64 = false;
                    MhyOp op = MhyOp::NONE;
                    if (decode_arith_op(p, is_64, op) && is_64 && rd(p) == 0 && rt.Has[rm(p)] && rt.X[rm(p)] > 0x10000000ULL) {
                        str_bls++;
                        cand_str_pc = branch_target(ik, pc + k);
                        break;
                    }
                }
            }
        }

        if (str_bls >= 2) {
            get_td_pc = pc;
            get_str_pc = cand_str_pc;
            cfg.meta_typedef_stride = detected_stride;
            cfg.rva_typedef_table = allocs[matched_alloc].store_rva;
            cfg.total_typedefs = (uint32_t)allocs[matched_alloc].count;
            if ((size_t)(matched_alloc + 1) < allocs.size()) {
                cfg.rva_type_table = allocs[matched_alloc + 1].store_rva;
                cfg.total_methods = (uint32_t)allocs[matched_alloc + 1].count;
            }
            if (log_file) {
                fprintf(log_file, "[SCAN] Matched GetTypeInfoFromTypeDefinitionIndex at 0x%X (stride=0x%X, alloc=#%d N=%u)\n",
                        get_td_pc, detected_stride, matched_alloc + 1, cfg.total_typedefs);
            }
            break;
        }
    }

    // Pass 4: Extract TypeDef base, name/ns keys, fcount/mcount/parent keys, typePtrs from get_td_pc
    if (get_td_pc != 0) {
        RegTracker rt(&tr);
        bool got_td_base = false, got_type_ptrs = false;
        int str_bl_idx = 0;

        for (uint32_t pc = get_td_pc; pc < get_td_pc + 0x600 && pc < vm_end; pc += 4) {
            uint32_t ins = vm_u32(pc);
            rt.step(ins, pc);

            if (!got_td_base && (ins & 0xFFE0FC00U) == 0x8B000000U) {
                int r_m = rm(ins);
                if (rt.Has[r_m] && rt.X[r_m] > 0x100000ULL && rt.X[r_m] < 0x10000000ULL) {
                    for (uint32_t b = 4; b <= 24; b += 4) {
                        uint32_t prev = vm_u32(pc - b);
                        if ((prev & 0x7FE00000U) == 0x52800000U && ((prev >> 5) & 0xFFFFU) == cfg.meta_typedef_stride) {
                            cfg.meta_typedef_base = (uint32_t)rt.X[r_m];
                            got_td_base = true;
                            break;
                        }
                    }
                }
            }

            if ((ins & 0xFC000000U) == 0x94000000U && pc >= 24 && branch_target(ins, pc) == get_str_pc) {
                for (uint32_t b = 4; b <= 12; b += 4) {
                    uint32_t prev1 = vm_u32(pc - b);
                    bool is_64 = false;
                    MhyOp op = MhyOp::NONE;
                    if (decode_arith_op(prev1, is_64, op) && is_64 && rd(prev1) == 0 && rt.Has[rm(prev1)] && rt.X[rm(prev1)] > 0x10000000ULL) {
                        str_bl_idx++;
                        uint32_t field_off = 0;
                        for (uint32_t lb = b + 4; lb <= 32; lb += 4) {
                            uint32_t lp = vm_u32(pc - lb);
                            if ((lp & 0xFFE00C00U) == 0xF8400000U) {
                                field_off = (lp >> 12) & 0x1FFU;
                                break;
                            } else if ((lp & 0xFFC00000U) == 0xF9400000U) {
                                field_off = ((lp >> 10) & 0xFFFU) << 3;
                                break;
                            }
                        }
                        if (str_bl_idx == 1 && field_off > 0) {
                            cfg.td_name_off = field_off;
                            cfg.td_name_op = op;
                            cfg.td_name_key = rt.X[rm(prev1)];
                        } else if (str_bl_idx == 2 && field_off > 0) {
                            cfg.td_ns_off = field_off;
                            cfg.td_ns_op = op;
                            cfg.td_ns_key = rt.X[rm(prev1)];
                        }
                        break;
                    }
                }
            }

            if (!got_type_ptrs && (ins & 0xFFE0FC00U) == 0xF8607800U) {
                int r_n = rn(ins);
                if (rt.Has[r_n] && rt.X[r_n] > 0x10000000ULL && rt.X[r_n] < 0x30000000ULL) {
                    cfg.rva_type_ptrs = (uintptr_t)rt.X[r_n];
                    got_type_ptrs = true;
                }
            }

            // STRH Wt, [X?, #0x110] (field_count) or #0x120 (method_count)
            if ((ins & 0xFFC00000U) == 0x79000000U && pc >= 16) {
                uint32_t klass_off = ((ins >> 10) & 0xFFFU) << 1;
                if (klass_off == 0x110U || klass_off == 0x120U) {
                    uint32_t op_ins = vm_u32(pc - 4);
                    bool is_64 = false;
                    MhyOp op = MhyOp::NONE;
                    uint32_t ldrh_ins = vm_u32(pc - 12);
                    if ((ldrh_ins & 0xFFC00000U) != 0x79400000U) ldrh_ins = vm_u32(pc - 16);
                    if (decode_arith_op(op_ins, is_64, op) && (ldrh_ins & 0xFFC00000U) == 0x79400000U && rt.Has[rm(op_ins)]) {
                        uint32_t td_off = ((ldrh_ins >> 10) & 0xFFFU) << 1;
                        uint16_t k16 = (uint16_t)(rt.X[rm(op_ins)] & 0xFFFFU);
                        if (klass_off == 0x110U) {
                            cfg.td_fcount_off = td_off;
                            cfg.td_fcount_op = op;
                            cfg.td_fcount_key = k16;
                        } else {
                            cfg.td_mcount_off = td_off;
                            cfg.td_mcount_op = op;
                            cfg.td_mcount_key = k16;
                        }
                    }
                }
            }

            // CMN Wn, #1 (parent typeIndex)
            if ((ins & 0xFFFFFC1FU) == 0x3100041FU && pc > get_td_pc + 0x180) {
                uint32_t op_ins = vm_u32(pc - 4);
                bool is_64 = false;
                MhyOp op = MhyOp::NONE;
                uint32_t ldr_ins = vm_u32(pc - 16);
                if ((ldr_ins & 0xFFC00000U) != 0xB9400000U) ldr_ins = vm_u32(pc - 12);
                if (decode_arith_op(op_ins, is_64, op) && (ldr_ins & 0xFFC00000U) == 0xB9400000U && rt.Has[rm(op_ins)]) {
                    cfg.td_parent_off = ((ldr_ins >> 10) & 0xFFFU) << 2;
                    cfg.td_parent_op = op;
                    cfg.td_parent_key = (uint32_t)rt.X[rm(op_ins)];
                }
            }
        }
    }

    // Pass 5: Extract GetStringFromIndex constants via LDR [rva_global_metadata_ptr]
    if (get_str_pc >= text_start && get_str_pc + 0x380 < text_end) {
        RegTracker rt(&tr);
        for (uint32_t pc = get_str_pc; pc < get_str_pc + 0x380; pc += 4) {
            uint32_t ins = vm_u32(pc);
            rt.step(ins, pc);
            if ((ins & 0xFFC00000U) == 0xF9400000U && rn(ins) != 31 && rt.Has[rn(ins)]) {
                uint64_t addr = rt.X[rn(ins)] + (((ins >> 10) & 0xFFFU) << 3);
                if (addr == cfg.rva_global_metadata_ptr) {
                    uint32_t sbase = 0;
                    int madd_count = 0;
                    for (uint32_t k = 4; k < 0xA0; k += 4) {
                        uint32_t i2 = vm_u32(pc + k);
                        rt.step(i2, pc + k);
                        if (k <= 20 && (i2 & 0xFF000000U) == 0x91000000U) {
                            sbase += ((i2 >> 10) & 0xFFFU) << (((i2 >> 22) & 3U) == 1U ? 12 : 0);
                        }
                        if ((i2 & 0xFFE08000U) == 0x9B000000U) {
                            int r_m = rm(i2), r_a = ra(i2);
                            if (rt.Has[r_m] && rt.Has[r_a] && rt.X[r_m] > 0x10000000ULL) {
                                madd_count++;
                                if (madd_count == 1) {
                                    cfg.str_mul = rt.X[r_m];
                                    cfg.str_init_add = rt.X[r_a];
                                } else if (madd_count == 2) {
                                    cfg.str_step_add = rt.X[r_a];
                                    uint32_t prev = vm_u32(pc + k - 4);
                                    if ((prev & 0x7FE0FC00U) == 0x0B000000U && rt.Has[rm(prev)]) {
                                        cfg.str_step_w = (uint32_t)rt.X[rm(prev)];
                                    }
                                    break;
                                }
                            }
                        }
                    }
                    if (sbase > 0) cfg.meta_string_base = sbase;
                    break;
                }
            }
        }
    }

    // Pass 6: Method::GetName
    if (get_str_pc != 0) {
        for (uint32_t pc = vm_start + 36; pc < vm_end; pc += 4) {
            uint32_t ins = vm_u32(pc);
            if (((ins & 0xFC000000U) == 0x14000000U || (ins & 0xFC000000U) == 0x94000000U) &&
                branch_target(ins, pc) == get_str_pc) {
                RegTracker rt(&tr);
                bool has_ldur_c = false;
                for (uint32_t k = pc - 32; k < pc; k += 4) {
                    uint32_t p = vm_u32(k);
                    rt.step(p, k);
                    if ((p & 0xFFE00C00U) == 0xF8400000U && ((p >> 12) & 0x1FFU) == 0x0CU) {
                        has_ldur_c = true;
                    }
                }
                if (has_ldur_c) {
                    for (uint32_t b = 4; b <= 12; b += 4) {
                        uint32_t p1 = vm_u32(pc - b);
                        bool is_64 = false;
                        MhyOp op = MhyOp::NONE;
                        if (decode_arith_op(p1, is_64, op) && is_64 && rd(p1) == 0 && rt.Has[rm(p1)]) {
                            cfg.md_name_off = 0x0CU;
                            cfg.md_name_op = op;
                            cfg.md_name_key = rt.X[rm(p1)];
                            break;
                        }
                    }
                    break;
                }
            }
        }
    }

    // Pass 7: SetupFieldsLocked
    if (get_str_pc != 0) {
        for (uint32_t pc = vm_start; pc + 0x180 < vm_end; pc += 4) {
            if (vm_u32(pc) == 0x52800401U && vm_u32(pc + 4) == 0x52800002U) {
                RegTracker rf(&tr);
                bool found_fn_bl = false;
                for (uint32_t k = pc + 8; k < pc + 0x180; k += 4) {
                    uint32_t i2 = vm_u32(k);
                    rf.step(i2, k);
                    if (!found_fn_bl && (i2 & 0xFFE0FC00U) == 0x8B000000U &&
                        rf.Has[rm(i2)] && rf.X[rm(i2)] > 0x1000000ULL && rf.X[rm(i2)] < 0x10000000ULL) {
                        cfg.meta_fielddef_base = (uint32_t)rf.X[rm(i2)];
                    }
                    bool is_64 = false;
                    MhyOp aop = MhyOp::NONE;
                    if (decode_arith_op(i2, is_64, aop) && !is_64 && k >= pc + 16) {
                        uint32_t prev3 = vm_u32(k - 12);
                        if ((prev3 & 0xFFC00000U) == 0xB9400000U && (((prev3 >> 10) & 0xFFFU) << 2) == 0x28U && rf.Has[rm(i2)]) {
                            cfg.td_fstart_off = 0x28U;
                            cfg.td_fstart_op = aop;
                            cfg.td_fstart_key = (uint32_t)rf.X[rm(i2)];
                        }
                    }
                    if ((i2 & 0xFFE0FC00U) == 0xF860D800U && k >= pc + 16) {
                        uint32_t p1 = vm_u32(k - 12);
                        bool is64_2 = false;
                        MhyOp op2 = MhyOp::NONE;
                        if (decode_arith_op(p1, is64_2, op2) && !is64_2 && rf.Has[rm(p1)]) {
                            cfg.fd_type_op = op2;
                            cfg.fd_type_key = (uint32_t)rf.X[rm(p1)];
                        }
                    }
                    if ((i2 & 0xFC000000U) == 0x94000000U && branch_target(i2, k) == get_str_pc) {
                        for (uint32_t b = 4; b <= 12; b += 4) {
                            uint32_t prev = vm_u32(k - b);
                            bool is64_3 = false;
                            MhyOp op3 = MhyOp::NONE;
                            if (decode_arith_op(prev, is64_3, op3) && is64_3 && rd(prev) == 0 && rf.Has[rm(prev)]) {
                                cfg.fd_name_op = op3;
                                cfg.fd_name_key = rf.X[rm(prev)];
                                found_fn_bl = true;
                                break;
                            }
                        }
                    }
                }
                if (found_fn_bl) break;
            }
        }
    }

    // Pass 8: SetupMethods mStart key
    if (get_mi_pc != 0) {
        for (uint32_t pc = vm_start + 0x48; pc < vm_end; pc += 4) {
            uint32_t ins = vm_u32(pc);
            if ((ins & 0xFC000000U) == 0x94000000U && branch_target(ins, pc) == get_mi_pc) {
                RegTracker rm2(&tr);
                for (uint32_t k = pc - 0x40; k < pc; k += 4) {
                    uint32_t i2 = vm_u32(k);
                    rm2.step(i2, k);
                    bool is_64 = false;
                    MhyOp op = MhyOp::NONE;
                    if (decode_arith_op(i2, is_64, op) && !is_64 && rm2.Has[rm(i2)] && rm2.X[rm(i2)] > 0x10000ULL) {
                        cfg.td_mstart_op = op;
                        cfg.td_mstart_key = (uint32_t)rm2.X[rm(i2)];
                        break;
                    }
                }
                break;
            }
        }
    }

    cfg.discovered = true;
    if (log_file) {
        fprintf(log_file,
                "[SCAN] Auto-discovered MHY01 config:\n"
                "  init=0x%X, getTD=0x%X, getStr=0x%X, getMI=0x%X\n"
                "  s_GlobalMetadata=0x%llX, s_TypeInfoTable=0x%llX (N=%u), TOTAL_METHODS=%u\n"
                "  strBase=0x%X, mul=0x%llX, initAdd=0x%llX, stepW=0x%X, stepAdd=0x%llX\n"
                "  tdBase=0x%X (stride=0x%X), mdBase=0x%X, fdBase=0x%X, mpRVA=0x%llX, typePtrs=0x%llX\n"
                "  td_name=(off=0x%X op=%d key=0x%llX), td_ns=(off=0x%X op=%d key=0x%llX)\n"
                "  td_mstart=(off=0x%X op=%d key=0x%X), td_mcount=(off=0x%X op=%d key=0x%X)\n"
                "  td_fstart=(off=0x%X op=%d key=0x%X), td_fcount=(off=0x%X op=%d key=0x%X)\n"
                "  md_name=(op=%d key=0x%llX), fd_name=(op=%d key=0x%llX)\n",
                init_pc, get_td_pc, get_str_pc, get_mi_pc,
                (unsigned long long)cfg.rva_global_metadata_ptr,
                (unsigned long long)cfg.rva_typedef_table,
                cfg.total_typedefs, cfg.total_methods,
                cfg.meta_string_base,
                (unsigned long long)cfg.str_mul,
                (unsigned long long)cfg.str_init_add,
                cfg.str_step_w,
                (unsigned long long)cfg.str_step_add,
                cfg.meta_typedef_base, cfg.meta_typedef_stride,
                cfg.meta_methoddef_base, cfg.meta_fielddef_base,
                (unsigned long long)cfg.rva_method_pointers,
                (unsigned long long)cfg.rva_type_ptrs,
                cfg.td_name_off, (int)cfg.td_name_op, (unsigned long long)cfg.td_name_key,
                cfg.td_ns_off, (int)cfg.td_ns_op, (unsigned long long)cfg.td_ns_key,
                cfg.td_mstart_off, (int)cfg.td_mstart_op, cfg.td_mstart_key,
                cfg.td_mcount_off, (int)cfg.td_mcount_op, cfg.td_mcount_key,
                cfg.td_fstart_off, (int)cfg.td_fstart_op, cfg.td_fstart_key,
                cfg.td_fcount_off, (int)cfg.td_fcount_op, cfg.td_fcount_key,
                (int)cfg.md_name_op, (unsigned long long)cfg.md_name_key,
                (int)cfg.fd_name_op, (unsigned long long)cfg.fd_name_key);
    }
    return true;
}
