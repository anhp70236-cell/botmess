#pragma once

#include <stdint.h>
#include <stddef.h>

struct ImageRange {
    uintptr_t base;
    uintptr_t text_start;
    uintptr_t text_end;
    intptr_t slide;
    char name[512];
};

bool safe_read(uintptr_t addr, void *out, size_t size);

template <typename T>
inline bool safe_read_val(uintptr_t addr, T &out) {
    return safe_read(addr, &out, sizeof(T));
}

uintptr_t untag_ptr(uintptr_t p);
bool safe_read_cstr(uintptr_t addr, char *buf, size_t max_len);
bool find_unity_image(ImageRange &out);
