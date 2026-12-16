#pragma once

#include "mhy_dumper.hpp"
#include "safe_mem.hpp"
#include <stdio.h>

bool has_standard_il2cpp_api(void);

bool dump_standard_il2cpp(
    const ImageRange &img,
    FILE *cs_file,
    FILE *json_file,
    FILE *sum_file,
    FILE *log_file,
    DumpStats &stats,
    DumpProgressFn progress_cb);
