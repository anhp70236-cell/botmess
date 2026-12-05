#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include "esp.h"
#include "overlay.h"
#include "stealth.h"
#include "config.h"
#include "mwre/il2cpp.h"

static int g_phase = 0;
static int g_attempts = 0;
static int g_matchStable = 0;
static BOOL g_started = NO;

static void Tick(void) {
    @autoreleasepool {
        g_attempts++;
        if (g_phase == 0) {
            if (!il2c::Resolve()) {
                if (g_attempts > 100) g_phase = 9;
                return;
            }
            Esp::Start();
            g_phase = 1;
            return;
        }
        if (g_phase == 1) {
            if (Esp::InMatch()) {
                g_matchStable++;
                if (g_matchStable >= 4 && !Overlay::IsRunning()) {
                    Overlay::Start();
                }
            } else {
                g_matchStable = 0;
                if (Overlay::IsRunning()) {
                    Overlay::Stop();
                }
            }
        }
    }
}

static void ScheduleTick(void) {
    double jitter = (double)arc4random_uniform(450) / 1000.0;
    NSTimeInterval iv = 0.85 + jitter;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(iv * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        Tick();
        ScheduleTick();
    });
}

static void SafeLateBoot(void) {
    if (g_started) return;
    g_started = YES;
    @autoreleasepool {
        Config::Load();
        Stealth::Init();
        ScheduleTick();
    }
}

__attribute__((constructor))
static void boot_entry(void) {
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                      object:nil
                                                       queue:[NSOperationQueue mainQueue]
                                                  usingBlock:^(NSNotification *note) {
        (void)note;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            SafeLateBoot();
        });
    }];
}