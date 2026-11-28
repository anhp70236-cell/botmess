/*
 * esp_engine.mm — ESP Locator
 * Quét nhân vật qua IL2CPP, tính toạ độ ESP trên màn hình.
 * CHỈ làm ESP — không aim, không hack gì khác.
 */

#import "esp_engine.h"
#import "unity_engine.h"
#import "il2cpp_bridge.h"
#import <os/log.h>
#import <cstring>
#import <cmath>
#import <mach/mach_time.h>

static os_log_t eLog() {
    static os_log_t l = os_log_create("com.esp.locator", "ESPEngine");
    return l;
}

namespace ESPEngine {

/* ── State ────────────────────────────────────────────────────── */
static ESPConfig           g_config;
static bool                g_ready = false;
static std::vector<ESPEntity> g_entities;

/* Danh sách raw objects (cập nhật mỗi scanInterval) */
struct RawEntity {
    void*   object;     /* Il2CppObject* của nhân vật */
    void*   transform;  /* Transform* */
    char    name[64];
};
static std::vector<RawEntity> g_rawEntities;

/* Timing */
static double  g_lastScanTime = 0;
static double  g_timebaseNs   = 0;

/* Il2CppClass* target (cached) */
static Il2CppClass* g_targetClass = nullptr;

/* Danh sách class name dự phòng để thử nếu target chính không tìm thấy */
static const char* g_fallbackClassNames[] = {
    "Player",
    "PlayerController",
    "NetworkPlayer",
    "BasePlayer",
    "Character",
    "CharacterController",
    "FPSPlayer",
    "ThirdPersonController",
    "PlayerMovement",
    "GamePlayer",
    nullptr
};

/* ── Helpers ──────────────────────────────────────────────────── */

static double nowSeconds() {
    if (g_timebaseNs == 0) {
        mach_timebase_info_data_t tb;
        mach_timebase_info(&tb);
        g_timebaseNs = (double)tb.numer / (double)tb.denom;
    }
    return (double)mach_absolute_time() * g_timebaseNs / 1e9;
}

static Il2CppClass* resolveTargetClass() {
    Il2CppImage* image = IL2CPPBridge::findImage(g_config.targetAssembly);
    if (!image) {
        /* Thử "Assembly-CSharp.dll" */
        image = IL2CPPBridge::findImage("Assembly-CSharp.dll");
    }
    if (!image) {
        os_log_error(eLog(), "Target assembly not found");
        return nullptr;
    }

    /* Thử class chính từ config */
    Il2CppClass* klass = IL2CPPBridge::findClass(
        image, g_config.targetNamespace, g_config.targetClassName);
    if (klass) {
        os_log_info(eLog(), "Target class: %{public}s", g_config.targetClassName);
        return klass;
    }

    /* Thử fallback class names */
    for (int i = 0; g_fallbackClassNames[i]; i++) {
        klass = IL2CPPBridge::findClass(image, "", g_fallbackClassNames[i]);
        if (klass) {
            os_log_info(eLog(), "Fallback target class: %{public}s", g_fallbackClassNames[i]);
            return klass;
        }
    }

    os_log_error(eLog(), "No target class found — ESP inactive");
    return nullptr;
}

/* ── Public API ───────────────────────────────────────────────── */

bool initialize(const ESPConfig& config) {
    if (g_ready) return true;
    g_config = config;

    if (!UnityEngine::isReady()) {
        os_log_error(eLog(), "Unity engine not ready");
        return false;
    }

    g_targetClass = resolveTargetClass();
    /* Không fail nếu chưa tìm thấy — sẽ retry khi scan */

    g_entities.reserve(config.maxEntities);
    g_rawEntities.reserve(config.maxEntities);
    g_lastScanTime = 0;

    g_ready = true;
    os_log_info(eLog(), "ESP engine initialized");
    return true;
}

bool isReady() { return g_ready; }

void updateConfig(const ESPConfig& config) {
    g_config = config;
    /* Nếu class name thay đổi, resolve lại */
    g_targetClass = resolveTargetClass();
}

bool needsRescan() {
    return (nowSeconds() - g_lastScanTime) >= g_config.scanInterval;
}

void scanEntities() {
    g_rawEntities.clear();
    g_lastScanTime = nowSeconds();

    if (!g_targetClass) {
        /* Retry tìm class */
        g_targetClass = resolveTargetClass();
        if (!g_targetClass) return;
    }

    /* FindObjectsOfType(targetClass) */
    Il2CppArray* arr = UnityEngine::Object::findObjectsOfType(g_targetClass);
    if (!arr || arr->max_length == 0) return;

    int count = (int)arr->max_length;
    if (count > g_config.maxEntities) count = g_config.maxEntities;

    void** elements = il2cpp_array_addr(arr);

    for (int i = 0; i < count; i++) {
        void* obj = elements[i];
        if (!obj) continue;

        /* Lấy Transform */
        void* transform = UnityEngine::Component::getTransform(obj);
        if (!transform) {
            /* Thử qua GameObject */
            void* go = UnityEngine::Component::getGameObject(obj);
            if (go) {
                transform = UnityEngine::GameObject::getTransform(go);
            }
        }
        if (!transform) continue;

        RawEntity raw;
        raw.object    = obj;
        raw.transform = transform;
        raw.name[0]   = 0;

        if (g_config.showName) {
            const char* n = UnityEngine::Object::getName(obj);
            strlcpy(raw.name, n, sizeof(raw.name));
        }

        g_rawEntities.push_back(raw);
    }
}

void updateScreenPositions() {
    g_entities.clear();

    if (g_rawEntities.empty()) return;

    /* Lấy camera chính */
    void* camera = UnityEngine::Camera::getMain();
    if (!camera) return;

    float screenW = UnityEngine::Camera::getPixelWidth(camera);
    float screenH = UnityEngine::Camera::getPixelHeight(camera);
    if (screenW <= 0 || screenH <= 0) return;

    /* Camera position */
    void* camTransform = UnityEngine::Component::getTransform(camera);
    Vector3 camPos = camTransform
        ? UnityEngine::Transform::getPosition(camTransform)
        : Vector3::zero();

    for (auto& raw : g_rawEntities) {
        Vector3 worldPos = UnityEngine::Transform::getPosition(raw.transform);

        /* Kiểm tra vị trí hợp lệ */
        if (worldPos.sqrMagnitude() < 0.001f) continue;

        /* Khoảng cách */
        float dist = camPos.distance(worldPos);
        if (dist > g_config.maxDistance || dist < 0.5f) continue;

        /* ── World to Screen: chân và đầu ─────────────────────── */
        Vector3 feetWorld = worldPos;
        Vector3 headWorld = {worldPos.x,
                             worldPos.y + g_config.characterHeight,
                             worldPos.z};

        Vector3 feetScreen = UnityEngine::Camera::worldToScreenPoint(camera, feetWorld);
        Vector3 headScreen = UnityEngine::Camera::worldToScreenPoint(camera, headWorld);

        /* Phải ở trước camera (z > 0) */
        if (feetScreen.z <= 0 || headScreen.z <= 0) continue;

        /* Unity screen: origin bottom-left, y lên.
         * iOS screen:  origin top-left,  y xuống.
         * → Flip Y */
        float feetY = screenH - feetScreen.y;
        float headY = screenH - headScreen.y;

        float boxH = fabsf(feetY - headY);
        if (boxH < 4.0f) continue; /* Quá nhỏ, bỏ qua */

        float boxW = boxH * g_config.boxWidthRatio;

        ESPEntity entity;
        entity.screenX   = headScreen.x - boxW / 2.0f;
        entity.screenY   = headY;        /* top-left Y */
        entity.boxWidth  = boxW;
        entity.boxHeight = boxH;
        entity.distance  = dist;
        entity.worldPos  = worldPos;
        strlcpy(entity.name, raw.name, sizeof(entity.name));

        g_entities.push_back(entity);
    }
}

const std::vector<ESPEntity>& getEntities() {
    return g_entities;
}

} /* namespace ESPEngine */
