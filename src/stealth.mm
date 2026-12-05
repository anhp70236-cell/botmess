#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "stealth.h"
#include "config.h"
#include "overlay.h"

static BOOL g_panic = NO;
static UITextField *g_shield = nil;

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

namespace Stealth {

void Init() {
    Settings &S = Config::Get();
    S.patchActk = false;
    S.stealthHooks = false;
    S.randomTiming = true;
    S.screenShield = true;
    S.master = false;
}

void StartAntiCheatPatcher() {}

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
        [[UILongPressGestureRecognizer alloc] initWithTarget:[UIGestureBridge shared]
                                                     action:@selector(fire:)];
    lp.numberOfTouchesRequired = 3;
    lp.minimumPressDuration = 0.9;
    [host addGestureRecognizer:lp];
}

}  // namespace Stealth