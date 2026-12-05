#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "esp.h"
#include "overlay.h"
#include "stealth.h"
#include "config.h"
#include "mwre/il2cpp.h"
#include "mwre/log.h"

static int g_phase = 0;
static int g_attempts = 0;
static BOOL g_started = NO;

static BOOL AnyScene(void) {
    if (@available(iOS 13.0, *)) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) return YES;
        }
        return NO;
    }
    return UIApplication.sharedApplication.windows.count > 0;
}

static void Tick(void) {
    @autoreleasepool {
        g_attempts++;
        if (g_phase == 0) {
            if (!il2c::Resolve()) {
                if (g_attempts > 250) { mwlog("boot:give-up api"); g_phase = 9; }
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
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        Tick();
        ScheduleTick();
    });
}

static void SafeLateBoot(void) {
    if (g_started) return;
    g_started = YES;
    @autoreleasepool {
        mwlog("--- MWRE safe late boot ---");
        Config::Load();
        @try {
            Stealth::Init();
        } @catch (NSException *e) {
            mwlog("boot:stealth-ex %s", e.reason.UTF8String ?: "?");
        }
        ScheduleTick();
    }
}

__attribute__((constructor))
static void mwre_bootstrap(void) {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        (void)note;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            SafeLateBoot();
        });
    }];
}