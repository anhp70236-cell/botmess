#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>

#include "stealth.h"
#include "config.h"
#include "overlay.h"
#include "mwre/log.h"

static BOOL g_panic = NO;
static UITextField *g_shield = nil;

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
    } else {
        g_panic = YES;
        Overlay::SetHidden(true);
    }
}
@end

namespace Stealth {

void Init() {
    // Zero-Patch Read-Only: tuyet doi khong sua __TEXT hay hook libc/dyld
    // de tranh anogs/anort phat hien toan ven bo nho.
    Settings &S = Config::Get();
    S.patchActk = false;
    S.stealthHooks = false;
    S.randomTiming = true;
    S.screenShield = true;
    mwlog("stealth:zero-patch-readonly-active");
}

void StartAntiCheatPatcher() {
    // Khong patch __TEXT tren UnityFramework (giu hash 100% nguyen ban)
}

void ApplyScreenShield(bool on) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        if (@available(iOS 13.0, *)) {
            for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
                if (![s isKindOfClass:UIWindowScene.class]) continue;
                for (UIWindow *w in ((UIWindowScene *)s).windows) {
                    if (w.windowLevel >= UIWindowLevelNormal && !w.isHidden) { win = w; break; }
                }
                if (win) break;
            }
        } else {
            for (UIWindow *w in UIApplication.sharedApplication.windows) {
                if (w.windowLevel >= UIWindowLevelNormal && !w.isHidden) { win = w; break; }
            }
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
        } else if (g_shield) {
            [g_shield removeFromSuperview];
            g_shield = nil;
        }
    });
}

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
        [[UILongPressGestureRecognizer alloc] initWithTarget:[MWPanicTarget shared]
                                                     action:@selector(fire:)];
    lp.numberOfTouchesRequired = 3;
    lp.minimumPressDuration = 1.0;
    [host addGestureRecognizer:lp];
}

}  // namespace Stealth