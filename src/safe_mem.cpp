#include "safe_mem.hpp"

#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <mach/mach.h>
#include <string.h>

extern "C" kern_return_t mach_vm_read_overwrite(
    vm_map_t target_task,
    mach_vm_address_t address,
    mach_vm_size_t size,
    mach_vm_address_t data,
    mach_vm_size_t *outsize);

bool safe_read(uintptr_t addr, void *out, size_t size) {
    if (addr < 0x10000ULL || size == 0) return false;
    mach_vm_size_t out_size = 0;
    kern_return_t kr = mach_vm_read_overwrite(
        mach_task_self(),
        (mach_vm_address_t)addr,
        (mach_vm_size_t)size,
        (mach_vm_address_t)out,
        &out_size);
    return kr == KERN_SUCCESS && out_size == size;
}

uintptr_t untag_ptr(uintptr_t p) {
    return p & 0x007FFFFFFFFFFFFFULL;
}

bool safe_read_cstr(uintptr_t addr, char *buf, size_t max_len) {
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

bool find_unity_image(ImageRange &out) {
    memset(&out, 0, sizeof(out));
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        if (strstr(name, "UnityFramework") || strstr(name, "libil2cpp")) {
            const struct mach_header_64 *hdr =
                (const struct mach_header_64 *)_dyld_get_image_header(i);
            if (!hdr || hdr->magic != MH_MAGIC_64) continue;

            out.base = (uintptr_t)hdr;
            out.slide = _dyld_get_image_vmaddr_slide(i);
            strncpy(out.name, name, sizeof(out.name) - 1);

            const uint8_t *cmd_ptr = (const uint8_t *)(hdr + 1);
            for (uint32_t c = 0; c < hdr->ncmds; c++) {
                const struct load_command *lc = (const struct load_command *)cmd_ptr;
                if (lc->cmd == LC_SEGMENT_64) {
                    const struct segment_command_64 *seg =
                        (const struct segment_command_64 *)lc;
                    if (strcmp(seg->segname, "__TEXT") == 0) {
                        const struct section_64 *sect =
                            (const struct section_64 *)(seg + 1);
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
