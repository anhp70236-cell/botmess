/*
 * main.mm — ESP Locator
 * Entry point cho dylib. Tự động chạy khi dylib được load vào process.
 *
 * ╔══════════════════════════════════════════════════════╗
 * ║  CHỈ CÓ CHỨC NĂNG ESP ĐỊNH VỊ NHÂN VẬT             ║
 * ║  Vẽ hình vuông quanh nhân vật + khoảng cách.         ║
 * ║  KHÔNG aim, KHÔNG wallhack xuyên tường,              ║
 * ║  KHÔNG speed hack, KHÔNG bất kỳ chức năng khác.      ║
 * ╚══════════════════════════════════════════════════════╝
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>

#import "il2cpp_bridge.h"
#import "unity_engine.h"
#import "esp_engine.h"
#import "esp_overlay.h"
#import "esp_config.h"

static os_log_t mainLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Main");
    return l;
}

/* ── Retry logic — game có thể chưa load xong IL2CPP ─────────── */
static int  g_retryCount   = 0;
static int  g_maxRetries   = 20;    /* Tối đa 20 lần × 2s = 40s chờ */
static bool g_initialized  = false;

static void attemptInitialize(void);

static void scheduleRetry(float seconds) {
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)),
        dispatch_get_main_queue(),
        ^{ attemptInitialize(); }
    );
}

static void attemptInitialize() {
    if (g_initialized) return;
    g_retryCount++;

    os_log_info(mainLog(), "ESP init attempt %d/%d", g_retryCount, g_maxRetries);

    /* 1. Resolve IL2CPP API */
    if (!IL2CPPBridge::initialize()) {
        if (g_retryCount < g_maxRetries) {
            os_log_info(mainLog(), "IL2CPP not ready, retry in 2s...");
            scheduleRetry(2.0f);
        } else {
            os_log_error(mainLog(), "IL2CPP init failed after %d retries — giving up", g_maxRetries);
        }
        return;
    }

    /* 2. Resolve Unity Engine */
    if (!UnityEngine::initialize()) {
        if (g_retryCount < g_maxRetries) {
            os_log_info(mainLog(), "Unity not ready, retry in 2s...");
            scheduleRetry(2.0f);
        } else {
            os_log_error(mainLog(), "Unity init failed after %d retries — giving up", g_maxRetries);
        }
        return;
    }

    /* 3. Load config */
    ESPConfig config = ESPConfigLoader::load();
    os_log_info(mainLog(), "Config: target=%{public}s.%{public}s maxDist=%.0f",
                config.targetNamespace, config.targetClassName, config.maxDistance);

    /* 4. Init ESP engine */
    if (!ESPEngine::initialize(config)) {
        os_log_error(mainLog(), "ESP engine init failed");
        return;
    }

    /* 5. Init overlay (vẽ trên main thread) */
    ESPOverlay::initialize(config);

    g_initialized = true;
    os_log_info(mainLog(), "═══ ESP Locator READY ═══");
}

/* ── Constructor — tự chạy khi dylib được load ────────────────── */
__attribute__((constructor))
static void esp_dylib_entry() {
    os_log_info(mainLog(), "═══════════════════════════════════════");
    os_log_info(mainLog(), "  ESP Locator v1.0 — dylib loaded");
    os_log_info(mainLog(), "  Chỉ ESP định vị nhân vật (hình vuông)");
    os_log_info(mainLog(), "═══════════════════════════════════════");

    /* Chờ 3 giây cho game load xong rồi mới init */
    scheduleRetry(3.0f);
}

/* ── Destructor ───────────────────────────────────────────────── */
__attribute__((destructor))
static void esp_dylib_exit() {
    ESPOverlay::shutdown();
    os_log_info(mainLog(), "ESP Locator unloaded");
}
