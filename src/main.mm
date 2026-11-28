/*
 * main.mm — KeyBypass v2.0
 * ═══════════════════════════════════════════════════
 * Entry point cho Universal Mod Menu Key/License Bypass.
 *
 * Constructor chạy ngay khi dylib load:
 *   Phase 1 (sync):  Hook network + UserDefaults ngay lập tức
 *   Phase 2 (async): Chờ UIKit ready → hook UI + scan runtime
 *
 * Thứ tự load: dylib này nên inject SAU mod menu dylib,
 * để mod menu load trước → ta hook system class → chặn verify.
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <pthread.h>
#import <dlfcn.h>
#import <unistd.h>

#import "bypass.h"

static bool g_initialized = false;

#pragma mark - ═══ App Ready Check ═══

static bool isAppReady() {
    @try {
        __block bool ready = false;
        void (^check)(void) = ^{
            @try {
                UIApplication *app = [UIApplication sharedApplication];
                if (!app) return;

                /* iOS 15+ */
                if (@available(iOS 15.0, *)) {
                    for (UIScene *scene in app.connectedScenes) {
                        if ([scene isKindOfClass:[UIWindowScene class]]) {
                            if (((UIWindowScene *)scene).keyWindow != nil) {
                                ready = true;
                                return;
                            }
                        }
                    }
                }

                /* Fallback */
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
                ready = (app.keyWindow != nil);
#pragma clang diagnostic pop
            } @catch (NSException *e) {
                ready = false;
            }
        };

        if ([NSThread isMainThread]) {
            check();
        } else {
            dispatch_sync(dispatch_get_main_queue(), check);
        }
        return ready;
    } @catch (NSException *e) {
        return false;
    }
}

#pragma mark - ═══ Background Init Thread ═══

static void *bypassInitThread(void *arg) {
    pthread_detach(pthread_self());

    BPLOG("KeyBypass: Phase 2 — waiting for UIKit...");
    sleep(3);

    /* Chờ UIApplication ready (tối đa 60s) */
    for (int i = 0; i < 30; i++) {
        if (isAppReady()) {
            BPLOG("KeyBypass: UIApplication ready after %ds", 3 + i * 2);
            break;
        }
        BPLOG("KeyBypass: Waiting for app... (%d/30)", i + 1);
        sleep(2);
    }

    /* Buffer thêm 2s cho mod menu dylib hoàn tất init */
    sleep(2);

    /* Init bypass layers với retry */
    int maxRetries = 15;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
        BPLOG("KeyBypass: Init attempt %d/%d", attempt, maxRetries);

        @autoreleasepool {
            @try {
                if (KeyBypass::initialize()) {
                    BPLOG("KeyBypass: ✅ Init succeeded on attempt %d", attempt);
                    g_initialized = true;
                    return NULL;
                }
            } @catch (NSException *e) {
                BPERR("KeyBypass: Init exception: %{public}s",
                      [[e reason] UTF8String]);
            }
        }

        int waitSec = (attempt < 3) ? 2 : (attempt < 6) ? 3 : 5;
        sleep(waitSec);
    }

    BPERR("KeyBypass: ❌ Failed after %d attempts", maxRetries);
    return NULL;
}

#pragma mark - ═══ Constructor / Destructor ═══

__attribute__((constructor))
static void keybypass_entry() {
    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.0 — Universal Menu Bypass");
    BPLOG("  Dylib loaded. Starting bypass engine...");
    BPLOG("═══════════════════════════════════════════");

    /* ── Phase 1: Hooks tức thì (Foundation-level) ───── */
    @try {
        KeyBypass::hookNetworkClasses();
        BPLOG("KeyBypass: Phase 1 — Network hooks ✅");
    } @catch (NSException *e) {
        BPERR("KeyBypass: Network hook failed: %{public}s",
              [[e reason] UTF8String]);
    }

    @try {
        KeyBypass::hookUserDefaults();
        BPLOG("KeyBypass: Phase 1 — UserDefaults hooks ✅");
    } @catch (NSException *e) {
        BPERR("KeyBypass: UserDefaults hook failed");
    }

    /* ── Phase 2: Background thread (cần UIKit) ──────── */
    pthread_t thread;
    int err = pthread_create(&thread, NULL, bypassInitThread, NULL);
    if (err != 0) {
        BPERR("KeyBypass: pthread_create failed: %d", err);
    }
}

__attribute__((destructor))
static void keybypass_exit() {
    BPLOG("KeyBypass v2.0 unloaded");
}

#pragma mark - ═══ KeyBypass::initialize ═══

namespace KeyBypass {

bool initialize() {
    if (g_initialized) return true;

    BPLOG("KeyBypass: Initializing UI + Runtime layers...");

    /* 1. Hook UIViewController (chặn key dialogs) */
    @try {
        hookUIClasses();
        BPLOG("KeyBypass: UI hooks ✅");
    } @catch (NSException *e) {
        BPERR("KeyBypass: UI hook exception");
    }

    /* 2. Scan ObjC runtime (patch verify methods) */
    @try {
        scanAndPatchRuntime();
        BPLOG("KeyBypass: Runtime scan ✅");
    } @catch (NSException *e) {
        BPERR("KeyBypass: Runtime scan exception");
    }

    /* 3. Start UI scanner (xoá blocking views liên tục) */
    @try {
        startUIScanner();
        BPLOG("KeyBypass: UI scanner ✅");
    } @catch (NSException *e) {
        BPERR("KeyBypass: UI scanner exception");
    }

    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.0 — ALL LAYERS ACTIVE");
    BPLOG("  Network ✅  Defaults ✅  UI ✅  Runtime ✅");
    BPLOG("═══════════════════════════════════════════");

    return true;
}

} /* namespace KeyBypass */
