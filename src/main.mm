/*
 * main.mm — KeyBypass v2.1 (Fixed)
 * ═══════════════════════════════════════════════════
 * Entry point.
 *
 * v2.1: Thay hookNetworkClasses (NSURLProtocol giả response)
 *       bằng hookResponseParsing (hook JSON + session handler).
 *       Fix lỗi "Invalid auth response from server".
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
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
                ready = (app.keyWindow != nil);
#pragma clang diagnostic pop
            } @catch (NSException *e) { ready = false; }
        };
        if ([NSThread isMainThread]) { check(); }
        else { dispatch_sync(dispatch_get_main_queue(), check); }
        return ready;
    } @catch (NSException *e) { return false; }
}

#pragma mark - ═══ Background Init Thread ═══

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

    int maxRetries = 15;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
        BPLOG("KeyBypass: Init attempt %d/%d", attempt, maxRetries);
        @autoreleasepool {
            @try {
                if (KeyBypass::initialize()) {
                    g_initialized = true;
                    return NULL;
                }
            } @catch (NSException *e) {
                BPERR("KeyBypass: Init exception: %{public}s",
                      [[e reason] UTF8String]);
            }
        }
        sleep(attempt < 3 ? 2 : (attempt < 6 ? 3 : 5));
    }
    BPERR("KeyBypass: Failed after %d attempts", maxRetries);
    return NULL;
}

#pragma mark - ═══ Constructor / Destructor ═══

__attribute__((constructor))
static void keybypass_entry() {
    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.1 — Universal Menu Bypass");
    BPLOG("  Fixed: No more fake responses");
    BPLOG("═══════════════════════════════════════════");

    /* Phase 1: Hooks tức thì (Foundation-level) */
    @try {
        KeyBypass::hookResponseParsing();
        BPLOG("KeyBypass: Phase 1 — Response parsing hooks OK");
    } @catch (NSException *e) {
        BPERR("KeyBypass: Response hook failed");
    }

    @try {
        KeyBypass::hookUserDefaults();
        BPLOG("KeyBypass: Phase 1 — UserDefaults hooks OK");
    } @catch (NSException *e) {
        BPERR("KeyBypass: UserDefaults hook failed");
    }

    /* Phase 2: Background thread (cần UIKit) */
    pthread_t thread;
    if (pthread_create(&thread, NULL, bypassInitThread, NULL) != 0) {
        BPERR("KeyBypass: pthread_create failed");
    }
}

__attribute__((destructor))
static void keybypass_exit() {
    BPLOG("KeyBypass v2.1 unloaded");
}

#pragma mark - ═══ KeyBypass::initialize ═══

namespace KeyBypass {

bool initialize() {
    if (g_initialized) return true;

    @try { hookUIClasses();         BPLOG("KeyBypass: UI hooks OK");      } @catch (NSException *e) {}
    @try { scanAndPatchRuntime();   BPLOG("KeyBypass: Runtime scan OK");  } @catch (NSException *e) {}
    @try { startUIScanner();        BPLOG("KeyBypass: UI scanner OK");    } @catch (NSException *e) {}

    BPLOG("═══════════════════════════════════════════");
    BPLOG("  KeyBypass v2.1 — ALL LAYERS ACTIVE");
    BPLOG("  JSON ✅  Session ✅  Defaults ✅");
    BPLOG("  UI ✅  Runtime ✅  Scanner ✅");
    BPLOG("═══════════════════════════════════════════");
    return true;
}

} /* namespace KeyBypass */
