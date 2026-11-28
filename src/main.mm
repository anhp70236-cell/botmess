/*
 * main.mm — KeyBypass v3.0 (Complete Rewrite)
 * ═══════════════════════════════════════════════════
 * Constructor chạy 3 phase:
 *
 * Phase 1 (NGAY LẬP TỨC trong constructor):
 *   - Hook NSJSONSerialization — patch MỌI parsed JSON
 *   - Hook NSURLSession — wrap completion handlers cho auth URLs
 *   - Hook NSUserDefaults — fake auth state
 *   → MỤC TIÊU: Chặn auth requests TRƯỚC khi mod menu gọi
 *
 * Phase 2 (Sau khi app ready, main thread):
 *   - Hook UIAlertController — dismiss key dialogs
 *   - Hook UIView setHidden/setAlpha/removeFromSuperview — bảo vệ menu views
 *   → MỤC TIÊU: Ngăn mod menu ẩn menu button
 *
 * Phase 3 (Background, delayed):
 *   - Scan ObjC runtime — patch MỌI bool method trên non-system classes
 *   - Menu finder — tìm và force-show menu views liên tục
 *   → MỤC TIÊU: Force menu hiện bất kể auth state
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <pthread.h>
#import <unistd.h>

#import "bypass.h"

static bool g_phase2Done = false;
static bool g_phase3Done = false;

#pragma mark - ═══ App Ready Check ═══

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

#pragma mark - ═══ Phase 2: UI Hooks ═══

static void runPhase2(void) {
    if (g_phase2Done) return;
    g_phase2Done = true;

    BPLOG("KeyBypass: Phase 2 — Installing UI hooks");
    @try { KeyBypass::hookUIAlertController(); } @catch (NSException *e) {}
    @try { KeyBypass::hookUIViewProtection();  } @catch (NSException *e) {}
    BPLOG("KeyBypass: Phase 2 complete");
}

#pragma mark - ═══ Phase 3: Runtime + Menu ═══

static void *phase3Thread(void *arg) {
    pthread_detach(pthread_self());
    BPLOG("KeyBypass: Phase 3 — Waiting for app ready...");

    // Chờ app ready (tối đa 60s)
    sleep(2);
    for (int i = 0; i < 30; i++) {
        if (isAppReady()) {
            BPLOG("KeyBypass: App ready after %ds", 2 + i * 2);
            break;
        }
        sleep(2);
    }

    // Đảm bảo Phase 2 đã chạy
    dispatch_sync(dispatch_get_main_queue(), ^{
        runPhase2();
    });

    sleep(1);

    // Runtime scan
    @autoreleasepool {
        @try { KeyBypass::scanAndPatchRuntime(); } @catch (NSException *e) {}
    }

    // Menu finder
    @autoreleasepool {
        @try { KeyBypass::startMenuFinder(); } @catch (NSException *e) {}
    }

    g_phase3Done = true;
    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v3.0 — ALL LAYERS ACTIVE");
    BPLOG("═══════════════════════════════════════════");
    return NULL;
}

#pragma mark - ═══ Constructor ═══

__attribute__((constructor))
static void keybypass_entry() {
    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v3.0 — Universal Menu Bypass");
    BPLOG("═══════════════════════════════════════════");

    /* ── Phase 1: Immediate hooks (TRƯỚC mọi thứ khác) ── */
    @try { KeyBypass::hookJSONParsing();  } @catch (NSException *e) {}
    @try { KeyBypass::hookNSURLSession(); } @catch (NSException *e) {}
    @try { KeyBypass::hookUserDefaults(); } @catch (NSException *e) {}
    BPLOG("KeyBypass: Phase 1 complete — Network/JSON/Defaults hooked");

    /* ── Phase 2: Schedule UI hooks on main thread ── */
    dispatch_async(dispatch_get_main_queue(), ^{
        runPhase2();
    });

    /* ── Phase 3: Background thread ── */
    pthread_t thread;
    pthread_create(&thread, NULL, phase3Thread, NULL);
}

__attribute__((destructor))
static void keybypass_exit() { BPLOG("KeyBypass v3.0 unloaded"); }

namespace KeyBypass {

bool initialize() {
    // Dùng cho compatibility — Phase 3 gọi trực tiếp
    return g_phase3Done;
}

} /* namespace KeyBypass */
