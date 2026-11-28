/*
 * unity_engine.mm — ESP Locator
 * Resolve và gọi Unity Engine methods qua IL2CPP (direct call).
 */

#import "unity_engine.h"
#import "il2cpp_bridge.h"
#import <os/log.h>
#import <cstring>

static os_log_t uLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Unity");
    return l;
}

/* ── Function pointer types cho direct call ───────────────────── */
typedef void*   (*fn_get_main_t)(const MethodInfo*);
typedef float   (*fn_camera_float_t)(void*, const MethodInfo*);
typedef Vector3 (*fn_w2s_t)(void*, Vector3, const MethodInfo*);
typedef Vector3 (*fn_get_position_t)(void*, const MethodInfo*);
typedef void*   (*fn_get_component_t)(void*, const MethodInfo*);
typedef bool    (*fn_get_bool_t)(void*, const MethodInfo*);
typedef Il2CppArray* (*fn_find_objects_t)(void*, const MethodInfo*);
typedef Il2CppObject* (*fn_get_name_t)(void*, const MethodInfo*);

/* ── Cached method pointers ───────────────────────────────────── */
static struct {
    /* Camera */
    const MethodInfo* cam_getMain;
    const MethodInfo* cam_getPixelWidth;
    const MethodInfo* cam_getPixelHeight;
    const MethodInfo* cam_w2s;
    const MethodInfo* cam_getFov;

    /* Transform */
    const MethodInfo* tf_getPos;

    /* Component */
    const MethodInfo* comp_getTransform;
    const MethodInfo* comp_getGameObject;

    /* GameObject */
    const MethodInfo* go_getTransform;
    const MethodInfo* go_getActiveSelf;

    /* Object */
    const MethodInfo* obj_findOfType;
    const MethodInfo* obj_getName;

    /* Il2CppClass* cho Camera, Transform, v.v. */
    Il2CppClass* cameraClass;
    Il2CppClass* transformClass;
    Il2CppClass* componentClass;
    Il2CppClass* gameObjectClass;
    Il2CppClass* objectClass;
} g = {};

static bool g_ready = false;

/* ── Tiện ích tìm class trong UnityEngine core module ─────────── */
static Il2CppClass* findUnityClass(const char* name) {
    /* Thử nhiều image name phổ biến */
    static const char* imageNames[] = {
        "UnityEngine.CoreModule",
        "UnityEngine.CoreModule.dll",
        "UnityEngine",
        "UnityEngine.dll",
        nullptr
    };
    for (int i = 0; imageNames[i]; i++) {
        Il2CppImage* img = IL2CPPBridge::findImage(imageNames[i]);
        if (!img) continue;
        Il2CppClass* klass = IL2CPPBridge::findClass(img, "UnityEngine", name);
        if (klass) return klass;
    }
    return nullptr;
}

namespace UnityEngine {

bool initialize() {
    if (g_ready) return true;
    if (!IL2CPPBridge::isReady()) return false;

    /* ── Resolve classes ──────────────────────────────────────── */
    g.cameraClass     = findUnityClass("Camera");
    g.transformClass  = findUnityClass("Transform");
    g.componentClass  = findUnityClass("Component");
    g.gameObjectClass = findUnityClass("GameObject");
    g.objectClass     = findUnityClass("Object");

    if (!g.cameraClass || !g.transformClass) {
        os_log_error(uLog(), "Failed to resolve core Unity classes");
        return false;
    }

    /* ── Resolve methods ──────────────────────────────────────── */
    g.cam_getMain       = IL2CPPBridge::findMethod(g.cameraClass, "get_main", 0);
    g.cam_getPixelWidth = IL2CPPBridge::findMethod(g.cameraClass, "get_pixelWidth", 0);
    g.cam_getPixelHeight= IL2CPPBridge::findMethod(g.cameraClass, "get_pixelHeight", 0);
    g.cam_w2s           = IL2CPPBridge::findMethod(g.cameraClass, "WorldToScreenPoint", 1);
    g.cam_getFov        = IL2CPPBridge::findMethod(g.cameraClass, "get_fieldOfView", 0);

    g.tf_getPos         = IL2CPPBridge::findMethod(g.transformClass, "get_position", 0);

    if (g.componentClass) {
        g.comp_getTransform  = IL2CPPBridge::findMethod(g.componentClass, "get_transform", 0);
        g.comp_getGameObject = IL2CPPBridge::findMethod(g.componentClass, "get_gameObject", 0);
    }

    if (g.gameObjectClass) {
        g.go_getTransform  = IL2CPPBridge::findMethod(g.gameObjectClass, "get_transform", 0);
        g.go_getActiveSelf = IL2CPPBridge::findMethod(g.gameObjectClass, "get_activeSelf", 0);
    }

    if (g.objectClass) {
        g.obj_findOfType = IL2CPPBridge::findMethod(g.objectClass, "FindObjectsOfType", 1);
        g.obj_getName    = IL2CPPBridge::findMethod(g.objectClass, "get_name", 0);
    }

    /* Minimum viable: Camera.main + Transform.position */
    if (!g.cam_getMain || !g.tf_getPos) {
        os_log_error(uLog(), "Missing critical Camera/Transform methods");
        return false;
    }

    g_ready = true;
    os_log_info(uLog(), "Unity engine bridge OK");
    return true;
}

bool isReady() { return g_ready; }

/* ══════════════════════════════════════════════════════════════ */
/*  Camera                                                       */
/* ══════════════════════════════════════════════════════════════ */

namespace Camera {

void* getMain() {
    if (!g.cam_getMain) return nullptr;
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_main_t>(g.cam_getMain);
    return fn ? fn(g.cam_getMain) : nullptr;
}

float getPixelWidth(void* cam) {
    if (!cam || !g.cam_getPixelWidth) return 0;
    auto fn = IL2CPPBridge::getMethodPointer<fn_camera_float_t>(g.cam_getPixelWidth);
    return fn ? fn(cam, g.cam_getPixelWidth) : 0;
}

float getPixelHeight(void* cam) {
    if (!cam || !g.cam_getPixelHeight) return 0;
    auto fn = IL2CPPBridge::getMethodPointer<fn_camera_float_t>(g.cam_getPixelHeight);
    return fn ? fn(cam, g.cam_getPixelHeight) : 0;
}

Vector3 worldToScreenPoint(void* cam, Vector3 pos) {
    if (!cam || !g.cam_w2s) return Vector3::zero();
    auto fn = IL2CPPBridge::getMethodPointer<fn_w2s_t>(g.cam_w2s);
    return fn ? fn(cam, pos, g.cam_w2s) : Vector3::zero();
}

float getFieldOfView(void* cam) {
    if (!cam || !g.cam_getFov) return 60.0f;
    auto fn = IL2CPPBridge::getMethodPointer<fn_camera_float_t>(g.cam_getFov);
    return fn ? fn(cam, g.cam_getFov) : 60.0f;
}

} /* namespace Camera */

/* ══════════════════════════════════════════════════════════════ */
/*  Transform                                                    */
/* ══════════════════════════════════════════════════════════════ */

namespace Transform {

Vector3 getPosition(void* tf) {
    if (!tf || !g.tf_getPos) return Vector3::zero();
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_position_t>(g.tf_getPos);
    return fn ? fn(tf, g.tf_getPos) : Vector3::zero();
}

} /* namespace Transform */

/* ══════════════════════════════════════════════════════════════ */
/*  Component                                                    */
/* ══════════════════════════════════════════════════════════════ */

namespace Component {

void* getTransform(void* comp) {
    if (!comp) return nullptr;
    const MethodInfo* m = g.comp_getTransform;
    if (!m) return nullptr;
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_component_t>(m);
    return fn ? fn(comp, m) : nullptr;
}

void* getGameObject(void* comp) {
    if (!comp) return nullptr;
    const MethodInfo* m = g.comp_getGameObject;
    if (!m) return nullptr;
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_component_t>(m);
    return fn ? fn(comp, m) : nullptr;
}

} /* namespace Component */

/* ══════════════════════════════════════════════════════════════ */
/*  GameObject                                                   */
/* ══════════════════════════════════════════════════════════════ */

namespace GameObject {

void* getTransform(void* go) {
    if (!go) return nullptr;
    const MethodInfo* m = g.go_getTransform;
    if (!m) return nullptr;
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_component_t>(m);
    return fn ? fn(go, m) : nullptr;
}

bool getActiveSelf(void* go) {
    if (!go) return false;
    const MethodInfo* m = g.go_getActiveSelf;
    if (!m) return false;
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_bool_t>(m);
    return fn ? fn(go, m) : false;
}

} /* namespace GameObject */

/* ══════════════════════════════════════════════════════════════ */
/*  Object                                                       */
/* ══════════════════════════════════════════════════════════════ */

namespace Object {

Il2CppArray* findObjectsOfType(Il2CppClass* klass) {
    if (!klass || !g.obj_findOfType) return nullptr;

    /* Cần truyền System.Type (Il2CppReflectionType*) */
    const auto& api = IL2CPPBridge::api();
    const Il2CppType* type = api.class_get_type(klass);
    if (!type) return nullptr;
    Il2CppObject* typeObj = api.type_get_object(type);
    if (!typeObj) return nullptr;

    void* params[] = { typeObj };
    Il2CppObject* result = IL2CPPBridge::invokeMethod(g.obj_findOfType, nullptr, params);
    return (Il2CppArray*)result;
}

static char g_nameBuf[256];

const char* getName(void* obj) {
    if (!obj || !g.obj_getName) return "?";
    auto fn = IL2CPPBridge::getMethodPointer<fn_get_name_t>(g.obj_getName);
    if (!fn) return "?";
    Il2CppObject* strObj = fn(obj, g.obj_getName);
    if (!strObj) return "?";

    Il2CppString* str = (Il2CppString*)strObj;
    int len = str->length;
    if (len <= 0) return "?";
    if (len > 250) len = 250;
    for (int i = 0; i < len; i++) {
        uint16_t c = str->chars[i];
        g_nameBuf[i] = (c < 128) ? (char)c : '?';
    }
    g_nameBuf[len] = 0;
    return g_nameBuf;
}

} /* namespace Object */

} /* namespace UnityEngine */
