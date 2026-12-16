#pragma once

#include "safe_mem.hpp"
#include <stdint.h>
#include <stdio.h>

enum class MhyOp : uint8_t {
    NONE = 0,
    EOR  = 1,
    ADD  = 2,
    SUB  = 3
};

struct MhyConfig {
    bool discovered;

    // Runtime RVAs in UnityFramework
    uintptr_t rva_global_metadata_ptr;
    uintptr_t rva_typedef_table;
    uintptr_t rva_type_table;
    uintptr_t rva_method_pointers;
    uintptr_t rva_type_ptrs;

    // Counts
    uint32_t total_typedefs;
    uint32_t total_methods;
    uint32_t total_fields;

    // String table & decryption
    uint32_t meta_string_base;
    uint64_t str_mul;
    uint64_t str_init_add;
    uint32_t str_step_w;
    uint64_t str_step_add;

    // TypeDefinition table (stride 0x5C)
    uint32_t meta_typedef_base;
    uint32_t meta_typedef_stride;

    uint32_t td_name_off;
    MhyOp    td_name_op;
    uint64_t td_name_key;

    uint32_t td_ns_off;
    MhyOp    td_ns_op;
    uint64_t td_ns_key;

    uint32_t td_parent_off;
    MhyOp    td_parent_op;
    uint32_t td_parent_key;

    uint32_t td_mstart_off;
    MhyOp    td_mstart_op;
    uint32_t td_mstart_key;

    uint32_t td_fstart_off;
    MhyOp    td_fstart_op;
    uint32_t td_fstart_key;

    uint32_t td_fcount_off;
    MhyOp    td_fcount_op;
    uint16_t td_fcount_key;

    uint32_t td_mcount_off;
    MhyOp    td_mcount_op;
    uint16_t td_mcount_key;

    uint32_t td_flags_off;

    // MethodDefinition table (stride 0x20)
    uint32_t meta_methoddef_base;
    uint32_t meta_methoddef_stride;
    uint32_t md_name_off;
    MhyOp    md_name_op;
    uint64_t md_name_key;
    uint32_t md_flags_off;
    uint16_t md_flags_add;
    uint32_t md_pcount_off;
    uint8_t  md_pcount_sub;

    // FieldDefinition table (stride 0x0C)
    uint32_t meta_fielddef_base;
    uint32_t meta_fielddef_stride;
    uint32_t fd_type_off;
    MhyOp    fd_type_op;
    uint32_t fd_type_key;
    uint32_t fd_name_off;
    MhyOp    fd_name_op;
    uint64_t fd_name_key;

    // Field offset tables
    uint32_t meta_type_map_base;
    uint32_t meta_foff_hdr_base;
    uint32_t meta_foff_val_base;
};

void init_default_petit_planet_v1_config(MhyConfig &cfg);
bool discover_mhy_config(const ImageRange &img, MhyConfig &cfg, FILE *log_file);
