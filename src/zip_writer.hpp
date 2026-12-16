#pragma once

#include <stdio.h>

bool create_zip_from_files(const char *zip_path, const char **file_paths, const char **entry_names, int count);
void write_json_escaped(FILE *f, const char *s);
