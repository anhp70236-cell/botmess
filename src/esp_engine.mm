/*
 * esp_engine.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Quét nhân vật bằng Unity API qua direct offset.
 * Tính toạ độ ESP trên màn hình.
 * Anti-crash: mọi API call đều wrap @try/@catch.
 * CHỈ ESP — không aim, không hack.
 */

#import "esp_engine.h"
#import "unity_engine.h"
#import "il2cpp_bridge.h"
#import <Foundation/Foundation.h>
#import <os/log.h>
#import <cstring>
#import <cmath>
#import <mach/mach_time.h>

static os_log_t eLog() {
    static os_log_t l = os_log_create("com.esp.locator", "ESPEngine");
    return l;
}

namespace ESPEngine {

static ESPConfig*              g_config = nullptr;
static bool                    g_ready = false;
static std::vector<ESPEntity>  g_entities;

struct RawEntity {
    void*   object;
    void*   transform;
    char    name[64];
};
static std::vector<RawEntity>  g_rawEntities;

static double   g_lastScanTime = 0;
static double   g_timebaseNs   = 0;
static float    g_fps          = 0;
static double   g_lastFrameTime = 0;
static int      g_frameCount   = 0;
static double   g_fpsTimer     = 0;

/* Il2CppClass* cho target — resolved qua IL2CPP API */
static void* g_targetType = nullptr;
static bool  g_targetResolveFailed = false;

/* Fallback class names */
static const char* g_fallbackClassNames[] = {
    "CharacterController",
    "Player", "PlayerController", "NetworkPlayer",
    "BasePlayer", "Character",
    "FPSPlayer", "ThirdPersonController", "PlayerMovement",
    "GamePlayer", "BattlePlayer", "CombatPlayer",
    "RoleEntity", "ActorEntity", "MWPlayer",
    nullptr
};

static double nowSeconds() {
    if (g_timebaseNs == 0) {
        mach_timebase_info_data_t tb;
        mach_timebase_info(&tb);
        g_timebaseNs = (double)tb.numer / (double)tb.denom;
    }
    return (double)mach_absolute_time() * g_timebaseNs / 1e9;
}

/* ── Resolve target type cho FindObjectsOfType ────────────── */
static void* resolveTargetType() {
    if (g_targetResolveFailed) return nullptr;

    @try {
        if (!IL2CPPBridge::isReady()) return nullptr;

        const auto& api = IL2CPPBridge::api();
        if (!api.domain_get || !api.class_from_name) return nullptr;

        /* Thử tìm assembly */
        Il2CppImage* image = IL2CPPBridge::findImage(g_config->targetAssembly);
        if (!image) image = IL2CPPBridge::findImage("Assembly-CSharp.dll");
        if (!image) image = IL2CPPBridge::findImage("Assembly-CSharp");

        Il2CppClass* klass = nullptr;

        if (image) {
            /* Thử class chính */
            klass = IL2CPPBridge::findClass(image, g_config->targetNamespace, g_config->targetClassName);

            /* Thử fallback */
            if (!klass) {
                for (int i = 0; g_fallbackClassNames[i]; i++) {
                    klass = IL2CPPBridge::findClass(image, "", g_fallbackClassNames[i]);
                    if (klass) {
                        os_log_info(eLog(), "Fallback class: %{public}s", g_fallbackClassNames[i]);
                        break;
                    }
                }
            }
        }

        if (!klass) {
            /* Metadata bị mã hoá → thử CharacterController (Unity built-in) */
            Il2CppImage* coreImg = IL2CPPBridge::findImage("UnityEngine.PhysicsModule");
            if (!coreImg) coreImg = IL2CPPBridge::findImage("UnityEngine.PhysicsModule.dll");
            if (coreImg) {
                klass = IL2CPPBridge::findClass(coreImg, "UnityEngine", "CharacterController");
                if (klass) {
                    os_log_info(eLog(), "Using CharacterController as target (encrypted metadata)");
                }
            }
        }

        if (!klass) {
            os_log_error(eLog(), "No target class found — marking as failed");
            g_targetResolveFailed = true;
            return nullptr;
        }

        /* Lấy System.Type cho FindObjectsOfType */
        if (!api.class_get_type || !api.type_get_object) return nullptr;
        const Il2CppType* type = api.class_get_type(klass);
        if (!type) return nullptr;
        Il2CppObject* typeObj = api.type_get_object(type);
        return typeObj;
    } @catch (NSException *e) {
        os_log_error(eLog(), "resolveTargetType exception: %{public}s",
                     [[e reason] UTF8String]);
        return nullptr;
    }
}

/* ── Public API ───────────────────────────────────────────── */

bool initialize(ESPConfig* config) {
    if (g_ready) return true;
    g_config = config;

    if (!UnityEngine::isReady()) return false;

    g_entities.reserve(config->maxEntities);
    g_rawEntities.reserve(config->maxEntities);
    g_lastScanTime = 0;
    g_targetResolveFailed = false;

    /* Resolve target type (có thể fail nếu IL2CPP chưa sẵn sàng) */
    g_targetType = resolveTargetType();

    g_ready = true;
    os_log_info(eLog(), "ESP engine initialized (target type: %s)",
                g_targetType ? "OK" : "pending");
    return true;
}

bool isReady() { return g_ready; }

bool needsRescan() {
    if (!g_config) return false;
    return (nowSeconds() - g_lastScanTime) >= g_config->scanInterval;
}

void scanEntities() {
    g_rawEntities.clear();
    g_lastScanTime = nowSeconds();

    @try {
        if (!g_targetType) {
            g_targetType = resolveTargetType();
            if (!g_targetType) return;
        }

        Il2CppArray* arr = UnityEngine::Object::findObjectsOfType(g_targetType);
        if (!arr) return;

        /* Safe access to max_length */
        uintptr_t arrAddr = (uintptr_t)arr;
        if (arrAddr < 0x100000) return;

        int count = (int)arr->max_length;
        if (count <= 0 || count > 1000) return; /* Sanity check */
        if (count > g_config->maxEntities) count = g_config->maxEntities;

        void** elements = il2cpp_array_addr(arr);
        if (!elements) return;

        for (int i = 0; i < count; i++) {
            void* obj = elements[i];
            if (!obj) continue;

            void* transform = nullptr;
            @try {
                transform = UnityEngine::Component::getTransform(obj);
                if (!transform) {
                    void* go = UnityEngine::Component::getGameObject(obj);
                    if (go) transform = UnityEngine::GameObject::getTransform(go);
                }
            } @catch (NSException *e) {
                continue;
            }
            if (!transform) continue;

            RawEntity raw;
            raw.object = obj;
            raw.transform = transform;
            raw.name[0] = 0;

            g_rawEntities.push_back(raw);
        }
    } @catch (NSException *e) {
        os_log_error(eLog(), "scanEntities exception: %{public}s",
                     [[e reason] UTF8String]);
    }
}

void updateScreenPositions() {
    g_entities.clear();

    /* FPS counter */
    double now = nowSeconds();
    g_frameCount++;
    if (now - g_fpsTimer >= 1.0) {
        g_fps = (float)g_frameCount / (float)(now - g_fpsTimer);
        g_frameCount = 0;
        g_fpsTimer = now;
    }

    if (g_rawEntities.empty()) return;

    @try {
        void* camera = UnityEngine::Camera::getMain();
        if (!camera) return;

        float screenW = UnityEngine::Camera::getPixelWidth(camera);
        float screenH = UnityEngine::Camera::getPixelHeight(camera);
        if (screenW <= 0 || screenH <= 0) return;

        void* camTransform = UnityEngine::Component::getTransform(camera);
        Vector3 camPos = camTransform
            ? UnityEngine::Transform::getPosition(camTransform)
            : Vector3::zero();

        for (auto& raw : g_rawEntities) {
            @try {
                Vector3 worldPos = UnityEngine::Transform::getPosition(raw.transform);
                if (worldPos.sqrMagnitude() < 0.001f) continue;

                float dist = camPos.distance(worldPos);
                if (dist > g_config->maxDistance || dist < 0.5f) continue;

                /* World to Screen: chân và đầu */
                Vector3 feetWorld = worldPos;
                Vector3 headWorld = {worldPos.x, worldPos.y + g_config->characterHeight, worldPos.z};

                Vector3 feetScreen = UnityEngine::Camera::worldToScreenPoint(camera, feetWorld);
                Vector3 headScreen = UnityEngine::Camera::worldToScreenPoint(camera, headWorld);

                if (feetScreen.z <= 0 || headScreen.z <= 0) continue;

                /* Flip Y: Unity bottom-left → iOS top-left */
                float feetY = screenH - feetScreen.y;
                float headY = screenH - headScreen.y;

                float boxH = fabsf(feetY - headY);
                if (boxH < 4.0f) continue;

                float boxW = boxH * g_config->boxWidthRatio;

                ESPEntity entity;
                entity.screenX   = headScreen.x - boxW / 2.0f;
                entity.screenY   = headY;
                entity.boxWidth  = boxW;
                entity.boxHeight = boxH;
                entity.distance  = dist;
                entity.worldPos  = worldPos;
                entity.isGrounded = false;
                entity.velocity  = 0;
                strlcpy(entity.name, raw.name, sizeof(entity.name));

                g_entities.push_back(entity);
            } @catch (NSException *e) {
                continue;
            }
        }
    } @catch (NSException *e) {
        os_log_error(eLog(), "updateScreenPositions exception");
    }
}

const std::vector<ESPEntity>& getEntities() { return g_entities; }
int getEntityCount() { return (int)g_entities.size(); }
float getCurrentFPS() { return g_fps; }

} /* namespace ESPEngine */
