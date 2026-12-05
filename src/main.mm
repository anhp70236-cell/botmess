// main.mm - v1.1.0
// Boot an toan: khong lam gi nang trong constructor, cho Unity/il2cpp san sang roi moi bat.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "esp.h"
#include "overlay.h"
#include "stealth.h"
#include "config.h"
#include "mwre/il2cpp.h"
#include "mwre/log.h"

static int g_phase = 0;          // 0=cho api, 1=cho UI, 2=da chay
static int g_attempts = 0;

static BOOL AnyScene(void) {
    if (@available(iOS 13.0, *)) { for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if ([s isKindOfClass:UIWindowScene.class]) return YES; } return NO; } return UIApplication.sharedApplication.windows.count > 0;
}

static void Tick(void) {
    @autoreleasepool {
        g_attempts++;

        if (g_phase == 0) {
            if (!il2c::Resolve()) {
                if (g_attempts > 200) { mwlog("boot:give-up api"); g_phase = 9; }
                return;
            }
            mwlog("boot:api-ok base=%p", il2c::Base());
            g_phase = 1;
        }

        if (g_phase == 1) {
            if (!AnyScene()) return;
            Overlay::Start();
            if (!Overlay::IsRunning()) return;
            mwlog("boot:overlay-up");
            g_phase = 2;
        }

        if (g_phase == 2) {
            if (!Overlay::IsRunning()) { g_phase = 1; return; }
            if (!Esp::Running() && Esp::Ready()) {
                Esp::Start();
                mwlog("boot:esp-start");
            }
        }
    }
}

static void ScheduleTick(void) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        Tick();
        ScheduleTick();
    });
}

__attribute__((constructor))
static void mwre_bootstrap(void) {
    @autoreleasepool {
        mwlog("=== MWRE 1.1.0 boot ===");
        Config::Load();

        @try {
            Stealth::Init();
        } @catch (NSException *e) {
            mwlog("boot:stealth-ex %s", e.reason.UTF8String ?: "?");
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            ScheduleTick();
        });
    }
}
