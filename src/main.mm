/*
 * main.mm — ESP Locator for MiniWorldRoyale v1.0.73
 * ═══════════════════════════════════════════════════
 * Entry point — SAFE injection, dùng pthread thay vì dispatch.
 *
 * ╔══════════════════════════════════════════════╗
 * ║  CHỈ ESP ĐỊNH VỊ NHÂN VẬT (HÌNH VUÔNG)      ║
 * ║  KHÔNG AIM • KHÔNG WALLHACK • KHÔNG SPEED    ║
 * ║  KHÔNG BẤT KỲ CHỨC NĂNG NÀO KHÁC            ║
 * ╚══════════════════════════════════════════════╝
 *
 * Anti-crash design:
 *   1. Constructor → tạo background thread (pthread)
 *   2. Thread sleep chờ game load hoàn tất
 *   3. Kiểm tra UIApplication đã sẵn sàng
 *   4. Resolve UnityFramework base → validate
 *   5. Init từng module với @try/@catch
 *   6. Nếu fail → retry với backoff
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <pthread.h>
#import <dlfcn.h>
#import <unistd.h>

#import "il2cpp_bridge.h"
#import "unity_engine.h"
#import "offsets.h"
#import "esp_engine.h"
#import "esp_overlay.h"
#import "esp_config.h"
#import "esp_menu.h"

static os_log_t mainLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Main");
    return l;
}

static bool      g_initialized  = false;
static ESPConfig g_config;

/* ── Kiểm tra UIApplication đã sẵn sàng chưa ───────────── */
static bool isAppReady() {
    @try {
        if (![NSThread isMainThread]) {
            __block bool ready = false;
            dispatch_sync(dispatch_get_main_queue(), ^{
                @try {
                    UIApplication *app = [UIApplication sharedApplication];
                    ready = (app != nil && app.keyWindow != nil);
                } @catch (NSException *e) {
                    ready = false;
                }
            });
            return ready;
        }
        UIApplication *app = [UIApplication sharedApplication];
        return (app != nil && app.keyWindow != nil);
    } @catch (NSException *e) {
        return false;
    }
}

/* ── Validate một function pointer ───────────────────────── */
static bool isValidPointer(void *ptr) {
    if (!ptr) return false;
    uintptr_t addr = (uintptr_t)ptr;
    /* arm64 iOS user-space address range check */
    return (addr > 0x100000 && addr < 0xFFFFFFFFFFFF);
}

/* ── Khởi tạo an toàn ───────────────────────────────────── */
static bool attemptInitialize() {
    if (g_initialized) return true;

    os_log_info(mainLog(), "ESP: Attempting initialization...");

    /* ── 1. Kiểm tra UnityFramework đã load chưa ─────── */
    uintptr_t base = getUnityFrameworkBase();
    if (!base) {
        os_log_info(mainLog(), "ESP: UnityFramework not loaded yet");
        return false;
    }
    os_log_info(mainLog(), "ESP: UnityFramework base = 0x%lx", (unsigned long)base);

    /* Validate base address bằng cách check magic number */
    @try {
        uint32_t magic = *(uint32_t *)base;
        if (magic != 0xFEEDFACF) { /* MH_MAGIC_64 */
            os_log_error(mainLog(), "ESP: Invalid Mach-O magic: 0x%X", magic);
            return false;
        }
    } @catch (NSException *e) {
        os_log_error(mainLog(), "ESP: Cannot read base address");
        return false;
    }

    /* ── 2. Init Unity Engine (direct offsets) ────────── */
    @try {
        if (!UnityEngine::initialize()) {
            os_log_info(mainLog(), "ESP: Unity engine init failed, will retry");
            return false;
        }
    } @catch (NSException *e) {
        os_log_error(mainLog(), "ESP: Unity init exception: %{public}s",
                     [[e reason] UTF8String]);
        return false;
    }

    /* ── 3. Init IL2CPP Bridge (optional) ─────────────── */
    @try {
        bool il2cppOK = IL2CPPBridge::initialize();
        if (!il2cppOK) {
            os_log_info(mainLog(), "ESP: IL2CPP partial — using fallback");
        }
    } @catch (NSException *e) {
        os_log_info(mainLog(), "ESP: IL2CPP init exception (non-fatal)");
    }

    /* ── 4. Load config ───────────────────────────────── */
    @try {
        g_config = ESPConfigLoader::load();
    } @catch (NSException *e) {
        g_config = ESPConfig::defaults();
    }

    /* ── 5. Init ESP Engine ───────────────────────────── */
    @try {
        if (!ESPEngine::initialize(&g_config)) {
            os_log_info(mainLog(), "ESP: Engine init failed, will retry");
            return false;
        }
    } @catch (NSException *e) {
        os_log_error(mainLog(), "ESP: Engine exception");
        return false;
    }

    /* ── 6. Init overlay + menu (PHẢI trên main thread) ── */
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            ESPOverlay::initialize(g_config);
            os_log_info(mainLog(), "ESP: Overlay initialized");
        } @catch (NSException *e) {
            os_log_error(mainLog(), "ESP: Overlay exception: %{public}s",
                         [[e reason] UTF8String]);
        }

        @try {
            ESPMenu::initialize(&g_config);
            os_log_info(mainLog(), "ESP: Menu initialized");
        } @catch (NSException *e) {
            os_log_error(mainLog(), "ESP: Menu exception: %{public}s",
                         [[e reason] UTF8String]);
        }
    });

    g_initialized = true;
    os_log_info(mainLog(), "═══════════════════════════════════");
    os_log_info(mainLog(), "  ESP Locator v1.0 — READY");
    os_log_info(mainLog(), "  Game: MiniWorldRoyale v1.0.73");
    os_log_info(mainLog(), "  Mode: ESP Only (hình vuông)");
    os_log_info(mainLog(), "═══════════════════════════════════");
    return true;
}

/* ── Background thread — chạy vòng lặp init ─────────────── */
static void *espInitThread(void *arg) {
    /* Detach thread — tự giải phóng khi kết thúc */
    pthread_detach(pthread_self());

    /* Đợi 5 giây cho game khởi động cơ bản */
    os_log_info(mainLog(), "ESP: Init thread started, sleeping 5s...");
    sleep(5);

    /* Chờ UIApplication sẵn sàng (tối đa 60s) */
    for (int i = 0; i < 30; i++) {
        if (isAppReady()) {
            os_log_info(mainLog(), "ESP: UIApplication ready after %ds", 5 + i * 2);
            break;
        }
        os_log_info(mainLog(), "ESP: Waiting for UIApplication... (%d/30)", i + 1);
        sleep(2);
    }

    /* Thêm 2s buffer sau khi app ready */
    sleep(2);

    /* Thử init với retry + backoff */
    int maxRetries = 20;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
        os_log_info(mainLog(), "ESP: Init attempt %d/%d", attempt, maxRetries);

        @autoreleasepool {
            @try {
                if (attemptInitialize()) {
                    os_log_info(mainLog(), "ESP: Init succeeded on attempt %d", attempt);
                    return NULL;
                }
            } @catch (NSException *e) {
                os_log_error(mainLog(), "ESP: Init exception on attempt %d: %{public}s",
                             attempt, [[e reason] UTF8String]);
            }
        }

        /* Backoff: 2s, 2s, 3s, 3s, 5s, 5s, ... */
        int waitSec = (attempt < 3) ? 2 : (attempt < 5) ? 3 : 5;
        sleep(waitSec);
    }

    os_log_error(mainLog(), "ESP: Failed after %d attempts", maxRetries);
    return NULL;
}

/* ── Constructor — KHÔNG dùng dispatch, dùng pthread ─────── */
__attribute__((constructor))
static void esp_dylib_entry() {
    /* Chỉ log — KHÔNG làm gì nặng trong constructor */
    os_log_info(mainLog(), "═══════════════════════════════════════════");
    os_log_info(mainLog(), "  ESP Locator v1.0 — MiniWorldRoyale");
    os_log_info(mainLog(), "  Dylib loaded. Starting init thread...");
    os_log_info(mainLog(), "  CHỈ ESP ĐỊNH VỊ — KHÔNG AIM/HACK KHÁC");
    os_log_info(mainLog(), "═══════════════════════════════════════════");

    /* Tạo background thread — an toàn hơn dispatch_after */
    pthread_t thread;
    int err = pthread_create(&thread, NULL, espInitThread, NULL);
    if (err != 0) {
        os_log_error(mainLog(), "ESP: pthread_create failed: %d", err);
    }
}

/* ── Destructor ───────────────────────────────────────────── */
__attribute__((destructor))
static void esp_dylib_exit() {
    @try {
        ESPMenu::shutdown();
        ESPOverlay::shutdown();
    } @catch (NSException *e) {
        /* Ignore */
    }
    os_log_info(mainLog(), "ESP Locator unloaded");
}
