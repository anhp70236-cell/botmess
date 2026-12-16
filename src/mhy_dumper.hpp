#pragma once

#include "safe_mem.hpp"
#include <stdint.h>
#include <stdio.h>

typedef void (*DumpProgressFn)(const char *status_utf8, float progress);

struct DumpStats {
    uint64_t classes;
    uint64_t methods;
    uint64_t methods_with_rva;
    uint64_t fields;
};

bool is_mhy_petit_planet(const ImageRange &img, const char *bundle_path);

bool dump_mhy_petit_planet(
    const ImageRange &img,
    const char *bundle_path,
    FILE *cs_file,
    FILE *json_file,
    FILE *sum_file,
    FILE *log_file,
    DumpStats &stats,
    DumpProgressFn progress_cb);
