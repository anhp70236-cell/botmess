/*
 * main.mm — KeyBypass v2.2 (Menu Activation)
 * ═══════════════════════════════════════════════════
 * v2.2: Thêm early scanner + window hook + menu activation.
 *
 * Phase 1 (constructor, tức thì):
 *   - Hook JSON parsing + NSURLSession
 *   - Hook UserDefaults
 *   - Hook UIWindow.addSubview (bắt key views ngay khi add)
 *   - Start early scanner (1s delay, bắt đầu xoá key views sớm)
 *
 * Phase 2 (background thread, sau khi app ready):
 *   - Hook UIViewController
 *   - Scan & patch ObjC runtime
 *   - Start full UI scanner
 *   - Activate hidden menus (tìm và force-show mod menu)
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <pthread.h>
#import <unistd.h>

#import "bypass.h"

static bool g_initialized = false;

static bool isAppReady() {
    @try {
        __block bool ready = false;
        void (^check)(void) = ^{
            @try {
                UIApplication *app = [UIApplication sharedApplication];
                if (!app) return;
                if (@available(iOS 15.0, *)) {
                    for (UIScene *scene in app.connectedScenes) {
                        if ([scene isKindOfClass:[UIWindowScene class]]) {
                            if (((UIWindowScene *)scene).keyWindow) { ready = true; return; }
                        }
                    }
                }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
                ready = (app.keyWindow != nil);
#pragma clang diagnostic pop
            } @catch (NSException *e) { ready = false; }
        };
        if ([NSThread isMainThread]) check();
        else dispatch_sync(dispatch_get_main_queue(), check);
        return ready;
    } @catch (NSException *e) { return false; }
}

static void *bypassInitThread(void *arg) {
    pthread_detach(pthread_self());
    BPLOG("KeyBypass: Phase 2 — waiting for UIKit...");
    sleep(3);

    for (int i = 0; i < 30; i++) {
        if (isAppReady()) {
            BPLOG("KeyBypass: App ready after %ds", 3 + i * 2);
            break;
        }
        sleep(2);
    }
    sleep(2);

    for (int attempt = 1; attempt <= 15; attempt++) {
        @autoreleasepool {
            @try {
                if (KeyBypass::initialize()) { g_initialized = true; return NULL; }
            } @catch (NSException *e) {}
        }
        sleep(attempt < 3 ? 2 : (attempt < 6 ? 3 : 5));
    }
    BPERR("KeyBypass: Failed after 15 attempts");
    return NULL;
}

__attribute__((constructor))
static void keybypass_entry() {
    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.2 — Universal Menu Bypass");
    BPLOG("═══════════════════════════════════════════");

    /* ── Phase 1: Immediate hooks ────────────────── */
    @try { KeyBypass::hookResponseParsing();  } @catch (NSException *e) {}
    @try { KeyBypass::hookUserDefaults();     } @catch (NSException *e) {}
    @try { KeyBypass::hookWindowAddSubview(); } @catch (NSException *e) {}
    @try { KeyBypass::startEarlyScanner();    } @catch (NSException *e) {}

    BPLOG("KeyBypass: Phase 1 complete");

    /* ── Phase 2: Background thread ──────────────── */
    pthread_t thread;
    pthread_create(&thread, NULL, bypassInitThread, NULL);
}

__attribute__((destructor))
static void keybypass_exit() { BPLOG("KeyBypass v2.2 unloaded"); }

namespace KeyBypass {

bool initialize() {
    if (g_initialized) return true;

    @try { hookUIClasses();       } @catch (NSException *e) {}
    @try { scanAndPatchRuntime(); } @catch (NSException *e) {}
    @try { startUIScanner();      } @catch (NSException *e) {}

    /* ── NEW v2.2: Activate hidden menus ─────────── */
    @try { activateHiddenMenus(); } @catch (NSException *e) {}

    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.2 — ALL LAYERS ACTIVE");
    BPLOG("═══════════════════════════════════════════");
    return true;
}

} /* namespace KeyBypass */
