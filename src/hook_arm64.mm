// hook_arm64.mm
#import <mach/mach.h>
#import <mach/vm_region.h>
#import <mach/vm_map.h>
#import <sys/mman.h>
#import <string.h>
#include "mwre/hook_arm64.h"
#import <dlfcn.h>
#import <unistd.h>
extern "C" int csops(pid_t pid, unsigned int ops, void *useraddr, size_t usersize);
static bool CanPatchCode(void) { static int c = -1; if (c != -1) return c == 1; uint32_t f = 0; if (csops(getpid(), 0, &f, sizeof(f)) == 0 && (f & 0x10000000u)) { c = 1; return true; } void* p = mmap(nullptr, vm_page_size, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0); if (p != MAP_FAILED && p != nullptr) { munmap(p, vm_page_size); c = 1; return true; } c = 0; return false; }

static const uint32_t kLdrX16 = 0x58000050u;   // ldr x16, #8
static const uint32_t kBrX16  = 0xD61F0200u;   // br  x16
static const uint32_t kRet    = 0xD65F03C0u;

// Dia chi co nam trong vung nho co quyen thuc thi khong (tranh patch nham vao data -> crash)
bool IsExecutable(const void* addr) {
    vm_address_t region = (vm_address_t)addr;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t count = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object = MACH_PORT_NULL;
    if (vm_region_64(mach_task_self(), &region, &size, VM_REGION_BASIC_INFO_64,
                     (vm_region_info_t)&info, &count, &object) != KERN_SUCCESS) {
        return false;
    }
    return (info.protection & VM_PROT_EXECUTE) &&
           (uintptr_t)addr >= (uintptr_t)region &&
           (uintptr_t)addr < (uintptr_t)region + size;
}

bool PatchBytes(void* addr, const void* data, size_t len) {
    if (!addr || !data || len == 0 || !CanPatchCode()) return false;
    uintptr_t page = (uintptr_t)addr & ~(uintptr_t)(vm_page_size - 1);
    size_t span = ((uintptr_t)addr + len) - page;
    size_t pages = (span + vm_page_size - 1) / vm_page_size;

    if (vm_protect(mach_task_self(), (vm_address_t)page, pages * vm_page_size,
                   FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) != KERN_SUCCESS) {
        return false;
    }
    memcpy(addr, data, len);
    __builtin___clear_cache((char*)addr, (char*)addr + len);
    vm_protect(mach_task_self(), (vm_address_t)page, pages * vm_page_size,
               FALSE, VM_PROT_READ | VM_PROT_EXECUTE);
    return true;
}

bool PatchRet(void* addr) {
    if (!addr || !IsExecutable(addr)) return false;
    return PatchBytes(addr, &kRet, sizeof(kRet));
}

static bool EmitAbsJump(uint32_t* out, void* dst) {
    out[0] = kLdrX16;
    out[1] = kBrX16;
    memcpy(&out[2], &dst, sizeof(dst));
    out[4] = 0;
    return true;
}

// Sao chep 1 instruction PC-relative sang trampoline.
// Tra ve false neu khong ho tro -> huy hook (khong patch).
static bool Relocate(uint32_t insn, uintptr_t srcAddr, uintptr_t dstAddr, uint32_t* out) {
    // B / BL
    if ((insn & 0x7C000000u) == 0x14000000u) {
        int64_t imm = (int64_t)(insn & 0x03FFFFFFu);
        if (imm & (1 << 25)) imm |= ~((int64_t)0x03FFFFFF);
        uintptr_t target = srcAddr + (uintptr_t)(imm << 2);
        int64_t delta = (int64_t)target - (int64_t)dstAddr;
        if (delta % 4 || delta < -(1 << 27) || delta >= (1 << 27)) return false;
        *out = (insn & 0xFC000000u) | ((uint32_t)((delta >> 2) & 0x03FFFFFFu));
        return true;
    }
    // ADRP / ADR
    if ((insn & 0x1F000000u) == 0x10000000u) {
        bool isPage = (insn & 0x80000000u) != 0;
        int64_t immlo = (insn >> 29) & 0x3;
        int64_t immhi = (insn >> 5) & 0x7FFFF;
        int64_t imm = (immhi << 2) | immlo;
        if (imm & (1 << 20)) imm |= ~((int64_t)0x1FFFFF);
        uintptr_t srcPage = isPage ? (srcAddr & ~(uintptr_t)0xFFF) : srcAddr;
        uintptr_t target  = srcPage + (uintptr_t)imm;
        uintptr_t dstPage = isPage ? (dstAddr & ~(uintptr_t)0xFFF) : dstAddr;
        int64_t delta = (int64_t)target - (int64_t)dstPage;
        if (delta < -(1 << 20) || delta >= (1 << 20)) return false;
        uint32_t enc = (uint32_t)((delta & 0x3) << 29) | (uint32_t)(((delta >> 2) & 0x7FFFF) << 5);
        *out = (insn & 0x9F00001Fu) | enc;
        return true;
    }
    // CBZ / CBNZ (imm19)
    if ((insn & 0x7E000000u) == 0x34000000u) {
        int64_t imm = (int64_t)((insn >> 5) & 0x7FFFF);
        if (imm & (1 << 18)) imm |= ~((int64_t)0x7FFFF);
        uintptr_t target = srcAddr + (uintptr_t)(imm << 2);
        int64_t delta = (int64_t)target - (int64_t)dstAddr;
        if (delta % 4 || delta < -(1 << 20) || delta >= (1 << 20)) return false;
        *out = (insn & ~(0x7FFFFu << 5)) | ((uint32_t)((delta >> 2) & 0x7FFFF) << 5);
        return true;
    }
    // TBZ / TBNZ (imm14)
    if ((insn & 0x7E000000u) == 0x36000000u) {
        int64_t imm = (int64_t)((insn >> 5) & 0x3FFF);
        if (imm & (1 << 13)) imm |= ~((int64_t)0x3FFF);
        uintptr_t target = srcAddr + (uintptr_t)(imm << 2);
        int64_t delta = (int64_t)target - (int64_t)dstAddr;
        if (delta % 4 || delta < -(1 << 15) || delta >= (1 << 15)) return false;
        *out = (insn & ~(0x3FFFu << 5)) | ((uint32_t)((delta >> 2) & 0x3FFF) << 5);
        return true;
    }
    // LDR (literal)
    if ((insn & 0x3B000000u) == 0x18000000u) {
        int64_t imm = (int64_t)((insn >> 5) & 0x7FFFF);
        if (imm & (1 << 18)) imm |= ~((int64_t)0x7FFFF);
        uintptr_t target = srcAddr + (uintptr_t)(imm << 2);
        int64_t delta = (int64_t)target - (int64_t)dstAddr;
        if (delta % 4 || delta < -(1 << 20) || delta >= (1 << 20)) return false;
        *out = (insn & ~(0x7FFFFu << 5)) | ((uint32_t)((delta >> 2) & 0x7FFFF) << 5);
        return true;
    }
    // con lai: khong phu thuoc PC
    *out = insn;
    return true;
}

void* HookInstall(void* target, void* replacement) {
    if (!target || !replacement || !CanPatchCode() || !IsExecutable(target)) return nullptr;

    uint32_t* tramp = (uint32_t*)mmap(nullptr, 4 * vm_page_size,
                                      PROT_READ | PROT_WRITE | PROT_EXEC,
                                      MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (tramp == MAP_FAILED) return nullptr;

    uint32_t* src = (uint32_t*)target;
    uint32_t buf[4];
    for (int i = 0; i < 4; i++) {
        if (!Relocate(src[i], (uintptr_t)&src[i], (uintptr_t)&tramp[i], &buf[i])) {
            munmap(tramp, 4 * vm_page_size);
            return nullptr;
        }
    }
    memcpy(tramp, buf, sizeof(buf));

    uint32_t back[5];
    EmitAbsJump(back, (void*)((uintptr_t)target + 16));
    memcpy(tramp + 4, back, sizeof(back));

    uint32_t prologue[5];
    EmitAbsJump(prologue, replacement);
    if (!PatchBytes(target, prologue, 16)) {
        munmap(tramp, 4 * vm_page_size);
        return nullptr;
    }
    return (void*)tramp;
}

extern "C" void MSHookFunction(void *symbol, void *replace, void **result) { void *orig = HookInstall(symbol, replace); if (result) *result = orig; }
extern "C" void *MSFindSymbol(const void *image, const char *name) { (void)image; if (!name) return nullptr; return dlsym(RTLD_DEFAULT, name[0] == '_' ? name + 1 : name); }
