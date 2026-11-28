/*
 * main.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════
 * Entry point. Tự khởi tạo khi dylib được load.
 *
 * ╔══════════════════════════════════════════════╗
 * ║  CHỈ ESP ĐỊNH VỊ NHÂN VẬT (HÌNH VUÔNG)      ║
 * ║  KHÔNG AIM • KHÔNG WALLHACK • KHÔNG SPEED    ║
 * ║  KHÔNG BẤT KỲ CHỨC NĂNG NÀO KHÁC            ║
 * ╚══════════════════════════════════════════════╝
 *
 * Flow:
 *   1. Constructor → chờ 3s cho game load
 *   2. Resolve UnityFramework base address
 *   3. Init Unity engine (direct offsets)
 *   4. Init IL2CPP bridge (cho FindObjectsOfType)
 *   5. Init ESP engine (quét entity)
 *   6. Init ESP overlay (vẽ boxes)
 *   7. Init ESP menu (UI ngang đẹp)
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <os/log.h>

#import "il2cpp_bridge.h"
#import "unity_engine.h"
#import "esp_engine.h"
#import "esp_overlay.h"
#import "esp_config.h"
#import "esp_menu.h"

static os_log_t mainLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Main");
    return l;
}

static int       g_retryCount   = 0;
static const int g_maxRetries   = 30;   /* 30 × 2s = 60s timeout */
static bool      g_initialized  = false;
static ESPConfig g_config;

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

    /* ── 1. Unity Engine (direct offsets) ─────────────────── */
    if (!UnityEngine::initialize()) {
        if (g_retryCount < g_maxRetries) {
            os_log_info(mainLog(), "Unity not ready, retry in 2s...");
            scheduleRetry(2.0f);
        } else {
            os_log_error(mainLog(), "Unity init failed after %d retries", g_maxRetries);
        }
        return;
    }

    /* ── 2. IL2CPP Bridge (cho FindObjectsOfType) ─────────── */
    /*      Có thể fail nếu metadata mã hoá — vẫn tiếp tục   */
    bool il2cppOK = IL2CPPBridge::initialize();
    if (!il2cppOK) {
        os_log_info(mainLog(), "IL2CPP bridge partial — will use fallback scanning");
    }

    /* ── 3. Load config ───────────────────────────────────── */
    g_config = ESPConfigLoader::load();
    os_log_info(mainLog(), "Config loaded: target=%{public}s maxDist=%.0f",
                g_config.targetClassName, g_config.maxDistance);

    /* ── 4. ESP Engine ────────────────────────────────────── */
    if (!ESPEngine::initialize(&g_config)) {
        if (g_retryCount < g_maxRetries) {
            scheduleRetry(2.0f);
            return;
        }
        os_log_error(mainLog(), "ESP engine init failed");
        return;
    }

    /* ── 5. ESP Overlay (vẽ boxes) ────────────────────────── */
    ESPOverlay::initialize(g_config);

    /* ── 6. ESP Menu (UI ngang) ───────────────────────────── */
    ESPMenu::initialize(&g_config);

    g_initialized = true;
    os_log_info(mainLog(), "═══════════════════════════════════");
    os_log_info(mainLog(), "  ESP Locator v1.0 — READY");
    os_log_info(mainLog(), "  Game: MiniWorldRoyale v1.0.73");
    os_log_info(mainLog(), "  Mode: ESP Only (hình vuông)");
    os_log_info(mainLog(), "═══════════════════════════════════");
}

/* ── Constructor ──────────────────────────────────────────── */
__attribute__((constructor))
static void esp_dylib_entry() {
    os_log_info(mainLog(), "═══════════════════════════════════════════");
    os_log_info(mainLog(), "  ESP Locator v1.0 — MiniWorldRoyale");
    os_log_info(mainLog(), "  Dylib loaded. Waiting for game init...");
    os_log_info(mainLog(), "  CHỈ ESP ĐỊNH VỊ — KHÔNG AIM/HACK KHÁC");
    os_log_info(mainLog(), "═══════════════════════════════════════════");

    scheduleRetry(3.0f);
}

/* ── Destructor ───────────────────────────────────────────── */
__attribute__((destructor))
static void esp_dylib_exit() {
    ESPMenu::shutdown();
    ESPOverlay::shutdown();
    os_log_info(mainLog(), "ESP Locator unloaded");
}
