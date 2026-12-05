// stealth.mm - v1.1.0
// Mac dinh KHONG hook libc (do la nguon crash so 1 tren app da ky lai).
// Chi bat khi nguoi dung tu bat trong menu, va chi co tac dung tren may JB.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#include <sys/types.h>
// iOS SDK khong phat sys/ptrace.h -> tu khai bao ham
extern "C" int ptrace(int _request, pid_t _pid, char *_addr, int _data);
#ifndef PT_DENY_ATTACH
#define PT_DENY_ATTACH 31
#endif
#import <mach/mach.h>
#import <mach/vm_page_size.h>
#import <string.h>

#include "stealth.h"
#include "config.h"
#include "overlay.h"
#include "esp.h"
#include "mwre/il2cpp.h"
#include "mwre/log.h"
#include "mwre/offsets_fallback.h"
#include "mwre/safe_mem.h"

using namespace mwre::off;

static BOOL g_panic = NO;
static UITextField *g_shield = nil;
static NSTimer *g_patchTimer = nil;
static int g_patchTries = 0;
static bool g_patched = false;

// ---------------------------------------------------------------- gesture target
@interface MWPanicTarget : NSObject
+ (instancetype)shared;
- (void)fire:(UILongPressGestureRecognizer *)g;
@end

@implementation MWPanicTarget
+ (instancetype)shared {
    static MWPanicTarget *s = nil;
    if (!s) s = [MWPanicTarget new];
    return s;
}
- (void)fire:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (g_panic) {
        g_panic = NO;
        Overlay::SetHidden(false);
        mwlog("stealth:PANIC off");
    } else {
        g_panic = YES;
        Overlay::SetHidden(true);
        mwlog("stealth:PANIC on");
    }
}
@end

namespace Stealth {

// ---------------------------------------------------------------- anti-debug
static void denyDebugger(void) {
    ptrace(PT_DENY_ATTACH, 0, 0, 0);
}

// ---------------------------------------------------------------- patch 1 ham -> ret
static bool patchRet(uint64_t rva, const char *label) {
    void *p = il2c::MethodRva(rva);
    if (!p) {
        mwlog("patch:%s rva=0x%llx khong nam trong __TEXT -> bo qua", label, rva);
        return false;
    }
    kern_return_t kr = vm_protect(mach_task_self(), (vm_address_t)p, 4, false,
                                  VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY | VM_PROT_EXECUTE);
    if (kr != KERN_SUCCESS) {
        mwlog("patch:%s vm_protect fail %d", label, kr);
        return false;
    }
    uint32_t ret = 0xD65F03C0u;   // arm64: ret
    memcpy(p, &ret, sizeof(ret));
    mwlog("patch:%s OK @%p", label, p);
    return true;
}

static bool patchAll(void) {
    bool any = false;
    any |= patchRet(MTH_ACTK_INJECTION_START, "injection.start");
    any |= patchRet(MTH_ACTK_INJECTION_START2, "injection.start2");
    any |= patchRet(MTH_ACTK_WALLHACK_START, "wallhack.start");
    any |= patchRet(MTH_ACTK_OBSCURED_START, "obscured.start");
    any |= patchRet(MTH_ACTK_SPEEDHACK_START, "speedhack.start");
    any |= patchRet(MTH_ACTK_TIME_START, "timecheat.start");
    any |= patchRet(MTH_ACTK_ONCHEAT_SHARED, "OnCheatingDetected");
    return any;
}

// ---------------------------------------------------------------- init
void Init() {
    Settings &S = Config::Get();
    if (!S.stealthHooks) {
        mwlog("stealth:libc-hooks OFF (mac dinh)");
        return;
    }
    denyDebugger();
    mwlog("stealth:anti-debug ON");
    // Khong hook open/stat/dyld: tren app da ky lai (ESign/TrollStore) hook libc
    // la nguyen nhan crash pho bien nhat. Can an jailbreak that thi chay tren
    // may JB voi tweak that (xem docs/ANTIBAN.md).
}

void StartAntiCheatPatcher() {
    if (!Config::Get().patchActk) {
        mwlog("stealth:ACTk patch OFF");
        return;
    }
    if (g_patched || g_patchTimer) return;

    g_patchTries = 0;
    g_patchTimer = [NSTimer timerWithTimeInterval:1.0
                                          repeats:YES
                                            block:^(NSTimer *t) {
        @autoreleasepool {
            g_patchTries++;
            void *k = il2c::Class("CodeStage.AntiCheat.Detectors.InjectionDetector", "InjectionDetector");
            if (!k) {
                if (g_patchTries > 40) { [t invalidate]; g_patchTimer = nil; }
                return;
            }
            if (patchAll()) {
                g_patched = true;
                mwlog("stealth:ACTk patched sau %d lan thu", g_patchTries);
            }
            [t invalidate];
            g_patchTimer = nil;
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:g_patchTimer forMode:NSRunLoopCommonModes];
}

// ---------------------------------------------------------------- screen shield
void ApplyScreenShield(bool on) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)s).windows) {
                if (w.windowLevel >= UIWindowLevelNormal && !w.isHidden) { win = w; break; }
            }
            if (win) break;
        }
        if (!win) return;

        if (on) {
            if (g_shield) return;
            g_shield = [[UITextField alloc] initWithFrame:CGRectMake(-4, -4, 2, 2)];
            g_shield.secureTextEntry = YES;
            g_shield.userInteractionEnabled = NO;
            g_shield.backgroundColor = UIColor.clearColor;
            g_shield.textColor = UIColor.clearColor;
            g_shield.text = @" ";
            [win addSubview:g_shield];
            [win sendSubviewToBack:g_shield];
            mwlog("stealth:screen-shield ON");
        } else if (g_shield) {
            [g_shield removeFromSuperview];
            g_shield = nil;
            mwlog("stealth:screen-shield OFF");
        }
    });
}

// ---------------------------------------------------------------- panic
void Panic() {
    g_panic = YES;
    Overlay::SetHidden(true);
    mwlog("stealth:PANIC");
}

void Restore() {
    g_panic = NO;
    Overlay::SetHidden(false);
}

bool IsPanic() { return g_panic; }

void InstallPanic(UIView *host) {
    if (!host) return;
    UILongPressGestureRecognizer *lp =
        [[UILongPressGestureRecognizer alloc] initWithTarget:[MWPanicTarget shared]
                                                     action:@selector(fire:)];
    lp.numberOfTouchesRequired = 3;
    lp.minimumPressDuration = 1.2;
    [host addGestureRecognizer:lp];
}

}  // namespace Stealth
