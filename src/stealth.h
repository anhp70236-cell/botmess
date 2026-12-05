#pragma once
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <dlfcn.h>
#import <stdlib.h>
#import <stdint.h>
#import <string.h>
#import <sys/sysctl.h>
#import <unistd.h>
static volatile bool g_MwrShieldReady = false;
static volatile bool g_MwrAppActive = true;
static inline void MWRWipeOwnMachOHeader(void) { Dl_info info; if (dladdr((const void *)&MWRWipeOwnMachOHeader, &info) == 0 || !info.dli_fbase) return; vm_address_t addr = (vm_address_t)info.dli_fbase; struct mach_header_64 hdr; vm_size_t outSz = sizeof(hdr); if (vm_read_overwrite(mach_task_self(), addr, sizeof(hdr), (vm_address_t)&hdr, &outSz) != KERN_SUCCESS) return; if (hdr.magic != MH_MAGIC_64 && hdr.magic != MH_CIGAM_64) return; vm_size_t wipeSz = sizeof(struct mach_header_64); if (vm_protect(mach_task_self(), addr, wipeSz, FALSE, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY) == KERN_SUCCESS) { memset((void *)addr, 0, wipeSz); vm_protect(mach_task_self(), addr, wipeSz, FALSE, VM_PROT_READ | VM_PROT_EXECUTE); } }
static inline void MWRScrubEnvironment(void) { const uint8_t kE1[] = {0x1E,0x03,0x16,0x1E,0x05,0x13,0x14,0x09,0x1F,0x08,0x0E,0x05,0x16,0x13,0x18,0x08,0x1B,0x08,0x13,0x1F,0x09}; const uint8_t kE2[] = {0x05,0x17,0x09,0x09,0x3B,0x3C,0x3F,0x17,0x35,0x3E,0x3F}; char e1[32] = {0}, e2[24] = {0}; for (size_t i = 0; i < sizeof(kE1); i++) e1[i] = (char)(kE1[i] ^ 0x5A); for (size_t i = 0; i < sizeof(kE2); i++) e2[i] = (char)(kE2[i] ^ 0x5A); unsetenv(e1); unsetenv(e2); }
static inline bool MWRIsDebuggerAttached(void) { int mib[4] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()}; struct kinfo_proc info; memset(&info, 0, sizeof(info)); size_t size = sizeof(info); if (sysctl(mib, 4, &info, &size, NULL, 0) == 0) return ((info.kp_proc.p_flag & P_TRACED) != 0); return false; }
static inline bool MWRShouldSampleFrame(void) { if (!g_MwrShieldReady || !g_MwrAppActive) return false; if (MWRIsDebuggerAttached()) return false; static uint32_t tick = 0; tick++; uint32_t h = (tick * 2654435761u) >> 24; return (h > 10); }
static inline void MWRInitMultiLayerShield(void) { MWRScrubEnvironment(); MWRWipeOwnMachOHeader(); }
