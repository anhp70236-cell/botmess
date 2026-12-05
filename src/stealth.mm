#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach-o/loader.h>

#include "stealth.h"
#include "config.h"
#include "overlay.h"

static BOOL g_panic = NO;

@interface UIGestureBridge : NSObject
+ (instancetype)shared;
- (void)fire:(UILongPressGestureRecognizer *)g;
@end

@implementation UIGestureBridge
+ (instancetype)shared {
    static UIGestureBridge *s = nil;
    if (!s) s = [UIGestureBridge new];
    return s;
}
- (void)fire:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (g_panic) {
        g_panic = NO;
        Overlay::SetHidden(false);
    } else {
        g_panic = YES;
        Overlay::SetHidden(true);
    }
}
@end

static void EraseOwnMachOHeader(void) {
    Dl_info info;
    if (!dladdr((const void *)&Stealth::Init, &info) || !info.dli_fbase) return;
    uint32_t *magic = (uint32_t *)info.dli_fbase;
    if (*magic != MH_MAGIC_64) return;
    if (vm_protect(mach_task_self(), (vm_address_t)magic, sizeof(uint32_t), false,
                   VM_PROT_READ | VM_PROT_WRITE) == KERN_SUCCESS) {
        *magic = 0;
        vm_protect(mach_task_self(), (vm_address_t)magic, sizeof(uint32_t), false,
                   VM_PROT_READ);
    }
}

namespace Stealth {

void Init() {
    Settings &S = Config::Get();
    S.patchActk = false;
    S.stealthHooks = false;
    S.randomTiming = true;
    S.screenShield = false;
    S.master = false;
    EraseOwnMachOHeader();
}

void StartAntiCheatPatcher() {}
void ApplyScreenShield(bool on) { (void)on; }

void Panic() {
    g_panic = YES;
    Overlay::SetHidden(true);
}

void Restore() {
    g_panic = NO;
    Overlay::SetHidden(false);
}

bool IsPanic() { return g_panic; }

void InstallPanic(UIView *host) {
    if (!host) return;
    UILongPressGestureRecognizer *lp =
        [[UILongPressGestureRecognizer alloc] initWithTarget:[UIGestureBridge shared]
                                                     action:@selector(fire:)];
    lp.numberOfTouchesRequired = 3;
    lp.minimumPressDuration = 0.9;
    [host addGestureRecognizer:lp];
}

}  // namespace Stealth