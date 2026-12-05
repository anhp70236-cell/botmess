// safe_mem.mm - doc bo nho co kiem tra + cache theo page
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <mach/mach.h>
#import <mach/vm_region.h>
#import <os/lock.h>

// Apple SDK khong phat mach_vm.h (stub #error) -> tu khai bao ham minh can.
extern "C" kern_return_t mach_vm_region(vm_map_t target_task,
                                        uint64_t *address,
                                        uint64_t *size,
                                        vm_region_flavor_t flavor,
                                        vm_region_info_t info,
                                        mach_msg_type_number_t *infoCnt,
                                        mach_port_t *object_name);
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <dlfcn.h>
#import <string.h>
#import <stdio.h>
#import <stdarg.h>

#include <unordered_map>

#include "mwre/safe_mem.h"
#include "mwre/log.h"

// ------------------------------------------------------------------ log
static char g_logPath[512];
static void ensureLogPath(void) {
    if (g_logPath[0]) return;
    NSString *f = [NSTemporaryDirectory() stringByAppendingPathComponent:@"uge.log"];
    strncpy(g_logPath, f.fileSystemRepresentation, sizeof(g_logPath) - 1);
}
void mwlog(const char *fmt, ...) {
    ensureLogPath();
    if (!g_logPath[0]) return;
    char buf[900];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    FILE *f = fopen(g_logPath, "a");
    if (!f) return;
    fprintf(f, "%s\n", buf);
    fclose(f);
}

namespace sm {

static os_unfair_lock g_lock = OS_UNFAIR_LOCK_INIT;
static std::unordered_map<uintptr_t, uint8_t> g_pages;  // page -> 0 none / 1 r / 2 rx
static bool g_regionOk = false;

static void *g_imgBase = nullptr;
struct Seg { uintptr_t a, b; int prot; };
static Seg g_segs[48];
static int g_nseg = 0;
static bool g_imgReady = false;

static const uintptr_t kPage = 4096;

// ------------------------------------------------------------------ region
static bool queryPage(uintptr_t page, bool *readable, bool *exec) {
    mach_vm_address_t addr = page;
    mach_vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t cnt = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t obj = MACH_PORT_NULL;
    kern_return_t kr = mach_vm_region(mach_task_self(), &addr, &size,
                                      VM_REGION_BASIC_INFO_64,
                                      (vm_region_info_t)&info, &cnt, &obj);
    if (obj != MACH_PORT_NULL) mach_port_deallocate(mach_task_self(), obj);
    if (kr != KERN_SUCCESS) { *readable = false; *exec = false; return false; }
    *readable = (info.protection & VM_PROT_READ) != 0;
    *exec = (info.protection & VM_PROT_EXECUTE) != 0;
    return true;
}

static uint8_t pageFlags(uintptr_t page) {
    os_unfair_lock_lock(&g_lock);
    auto it = g_pages.find(page);
    if (it != g_pages.end()) {
        uint8_t v = it->second;
        os_unfair_lock_unlock(&g_lock);
        return v;
    }
    os_unfair_lock_unlock(&g_lock);

    bool rd = false, ex = false;
    bool res = queryPage(page, &rd, &ex);
    uint8_t v = (res && rd) ? (ex ? 2 : 1) : 0;

    os_unfair_lock_lock(&g_lock);
    if (g_pages.size() > 300000) g_pages.clear();
    g_pages[page] = v;
    os_unfair_lock_unlock(&g_lock);
    return v;
}

bool CanRead(const void *a, size_t len) {
    if (!a || len == 0) return false;
    uintptr_t start = (uintptr_t)a;
    if (start < 0x1000) return false;
    uintptr_t end = start + len;
    if (end < start) return false;
    uintptr_t p0 = start & ~(kPage - 1);
    uintptr_t p1 = (end - 1) & ~(kPage - 1);
    for (uintptr_t p = p0; p <= p1; p += kPage) {
        if (pageFlags(p) == 0) return false;
    }
    return true;
}

bool ReadBytes(const void *addr, void *out, size_t len) {
    if (!out || len == 0) return false;
    if (!CanRead(addr, len)) return false;
    memcpy(out, addr, len);
    return true;
}

bool IsExecutable(const void *a) {
    if (!a) return false;
    return pageFlags((uintptr_t)a & ~(kPage - 1)) == 2;
}

// ------------------------------------------------------------------ image
static void parseImage(void *base) {
    if (!base || g_imgReady) return;
    struct mach_header_64 *mh = (struct mach_header_64 *)base;
    if (mh->magic != MH_MAGIC_64) return;

    const uint8_t *p = (const uint8_t *)base + sizeof(struct mach_header_64);
    uintptr_t textVmaddr = 0;
    bool haveText = false;

    for (uint32_t i = 0; i < mh->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmdsize < sizeof(struct load_command)) break;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *sg = (const struct segment_command_64 *)lc;
            if (!haveText && sg->fileoff == 0 && sg->filesize > 0) {
                textVmaddr = (uintptr_t)sg->vmaddr;
                haveText = true;
            }
        }
        p += lc->cmdsize;
    }
    if (!haveText) return;
    uintptr_t slide = (uintptr_t)base - textVmaddr;

    p = (const uint8_t *)base + sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < mh->ncmds && g_nseg < 47; i++) {
        const struct load_command *lc = (const struct load_command *)p;
        if (lc->cmdsize < sizeof(struct load_command)) break;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *sg = (const struct segment_command_64 *)lc;
            if (sg->vmsize > 0) {
                g_segs[g_nseg].a = slide + (uintptr_t)sg->vmaddr;
                g_segs[g_nseg].b = g_segs[g_nseg].a + (uintptr_t)sg->vmsize;
                g_segs[g_nseg].prot = sg->initprot;
                g_nseg++;
            }
        }
        p += lc->cmdsize;
    }
    g_imgReady = (g_nseg > 0);
}

void *ImageBase() { return g_imgBase; }
bool ImageReady() { return g_imgReady; }

bool ImageHas(uintptr_t off, size_t len, bool needExec) {
    if (!g_imgReady) return false;
    uintptr_t a = (uintptr_t)g_imgBase + off;
    uintptr_t b = a + len;
    for (int i = 0; i < g_nseg; i++) {
        if (a >= g_segs[i].a && b <= g_segs[i].b) {
            if (needExec && !(g_segs[i].prot & VM_PROT_EXECUTE)) return false;
            return true;
        }
    }
    return false;
}

bool Init() {
    void *sym = dlsym(RTLD_DEFAULT, "il2cpp_domain_get");
    if (!sym) sym = dlsym(RTLD_DEFAULT, "il2cpp_class_from_name");
    if (sym) {
        Dl_info di;
        if (dladdr(sym, &di) && di.dli_fbase) g_imgBase = di.dli_fbase;
    }
    if (g_imgBase) parseImage(g_imgBase);

    bool rd = false, ex = false;
    g_regionOk = queryPage((uintptr_t)&g_lock & ~(kPage - 1), &rd, &ex);
    mwlog("sm:init base=%p img=%d region=%d segs=%d", g_imgBase, (int)g_imgReady,
          (int)g_regionOk, g_nseg);
    return g_regionOk;
}

}  // namespace sm
