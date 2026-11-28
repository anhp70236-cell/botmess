/*
 * unity_engine.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Gọi Unity Engine API trực tiếp bằng offset từ UnityFramework binary.
 * Không cần IL2CPP runtime API — nhanh hơn và ổn định hơn.
 */

#import "unity_engine.h"
#import "offsets.h"
#import <os/log.h>

static os_log_t uLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Unity");
    return l;
}

/* ── Function pointer types ───────────────────────────────── */
typedef void*   (*fn_void_void)(void);
typedef float   (*fn_float_obj)(void*);
typedef int     (*fn_int_void)(void);
typedef bool    (*fn_bool_obj)(void*);
typedef void*   (*fn_ptr_obj)(void*);
typedef void*   (*fn_ptr_str)(void*);  /* Il2CppString* */
typedef void    (*fn_void_obj_outv3)(void*, Vector3*);
typedef void    (*fn_void_obj_v3_outv3)(void*, Vector3*, Vector3*);
typedef void*   (*fn_find_type)(void*, bool);

/* ── Cached function pointers ─────────────────────────────── */
static struct {
    fn_void_void        cam_getMain;
    fn_float_obj        cam_getPixelWidth;
    fn_float_obj        cam_getPixelHeight;
    fn_float_obj        cam_getFov;
    fn_void_obj_v3_outv3 cam_w2s_injected;

    fn_void_obj_outv3   tf_getPos_injected;
    fn_void_obj_outv3   tf_getLocalPos_injected;

    fn_ptr_obj          comp_getTransform;
    fn_ptr_obj          comp_getGameObject;

    fn_ptr_obj          go_getTransform;
    fn_bool_obj         go_getActiveSelf;
    fn_bool_obj         go_getActiveInHierarchy;

    fn_find_type        obj_findOfType;

    fn_int_void         screen_getWidth;
    fn_int_void         screen_getHeight;

    fn_float_obj        cc_getRadius;
    fn_float_obj        cc_getHeight;
    fn_bool_obj         cc_getIsGrounded;
    fn_void_obj_outv3   cc_getVelocity;
    fn_void_obj_outv3   cc_getCenter;
} g = {};

static bool g_ready = false;

namespace UnityEngine {

bool initialize() {
    if (g_ready) return true;

    uintptr_t base = getUnityFrameworkBase();
    if (!base) {
        os_log_error(uLog(), "UnityFramework base not found!");
        return false;
    }
    os_log_info(uLog(), "UnityFramework base: 0x%lx", (unsigned long)base);

    /* Camera */
    g.cam_getMain        = getFunc<fn_void_void>(Offsets::Camera::get_main);
    g.cam_getPixelWidth  = getFunc<fn_float_obj>(Offsets::Camera::get_pixelWidth);
    g.cam_getPixelHeight = getFunc<fn_float_obj>(Offsets::Camera::get_pixelHeight);
    g.cam_getFov         = getFunc<fn_float_obj>(Offsets::Camera::get_fieldOfView);
    g.cam_w2s_injected   = getFunc<fn_void_obj_v3_outv3>(Offsets::Camera::WorldToScreenPoint_Injected);

    /* Transform */
    g.tf_getPos_injected      = getFunc<fn_void_obj_outv3>(Offsets::Transform::get_position_Injected);
    g.tf_getLocalPos_injected = getFunc<fn_void_obj_outv3>(Offsets::Transform::get_localPosition_Injected);

    /* Component */
    g.comp_getTransform  = getFunc<fn_ptr_obj>(Offsets::Component::get_transform);
    g.comp_getGameObject = getFunc<fn_ptr_obj>(Offsets::Component::get_gameObject);

    /* GameObject */
    g.go_getTransform       = getFunc<fn_ptr_obj>(Offsets::GameObject::get_transform);
    g.go_getActiveSelf      = getFunc<fn_bool_obj>(Offsets::GameObject::get_activeSelf);
    g.go_getActiveInHierarchy = getFunc<fn_bool_obj>(Offsets::GameObject::get_activeInHierarchy);

    /* Object */
    g.obj_findOfType = getFunc<fn_find_type>(Offsets::Object::FindObjectsOfType);

    /* Screen */
    g.screen_getWidth  = getFunc<fn_int_void>(Offsets::Screen::get_width);
    g.screen_getHeight = getFunc<fn_int_void>(Offsets::Screen::get_height);

    /* CharacterController */
    g.cc_getRadius    = getFunc<fn_float_obj>(Offsets::CharacterController::get_radius);
    g.cc_getHeight    = getFunc<fn_float_obj>(Offsets::CharacterController::get_height);
    g.cc_getIsGrounded = getFunc<fn_bool_obj>(Offsets::CharacterController::get_isGrounded);
    g.cc_getVelocity  = getFunc<fn_void_obj_outv3>(Offsets::CharacterController::get_velocity_Injected);
    g.cc_getCenter    = getFunc<fn_void_obj_outv3>(Offsets::CharacterController::get_center_Injected);

    bool ok = g.cam_getMain && g.tf_getPos_injected && g.comp_getTransform;
    if (ok) {
        g_ready = true;
        os_log_info(uLog(), "Unity engine bridge OK (direct offsets)");
    } else {
        os_log_error(uLog(), "Failed to resolve critical offsets");
    }
    return ok;
}

bool isReady() { return g_ready; }

/* ══ Camera ═══════════════════════════════════════════════ */
namespace Camera {

void* getMain() {
    return g.cam_getMain ? g.cam_getMain() : nullptr;
}

float getPixelWidth(void* cam) {
    return (cam && g.cam_getPixelWidth) ? g.cam_getPixelWidth(cam) : 0;
}

float getPixelHeight(void* cam) {
    return (cam && g.cam_getPixelHeight) ? g.cam_getPixelHeight(cam) : 0;
}

float getFieldOfView(void* cam) {
    return (cam && g.cam_getFov) ? g.cam_getFov(cam) : 60.0f;
}

Vector3 worldToScreenPoint(void* cam, Vector3 worldPos) {
    Vector3 result = {0, 0, 0};
    if (cam && g.cam_w2s_injected) {
        g.cam_w2s_injected(cam, &worldPos, &result);
    }
    return result;
}

} /* Camera */

/* ══ Transform ════════════════════════════════════════════ */
namespace Transform {

Vector3 getPosition(void* tf) {
    Vector3 pos = {0, 0, 0};
    if (tf && g.tf_getPos_injected) {
        g.tf_getPos_injected(tf, &pos);
    }
    return pos;
}

Vector3 getLocalPosition(void* tf) {
    Vector3 pos = {0, 0, 0};
    if (tf && g.tf_getLocalPos_injected) {
        g.tf_getLocalPos_injected(tf, &pos);
    }
    return pos;
}

} /* Transform */

/* ══ Component ════════════════════════════════════════════ */
namespace Component {

void* getTransform(void* comp) {
    return (comp && g.comp_getTransform) ? g.comp_getTransform(comp) : nullptr;
}

void* getGameObject(void* comp) {
    return (comp && g.comp_getGameObject) ? g.comp_getGameObject(comp) : nullptr;
}

} /* Component */

/* ══ GameObject ═══════════════════════════════════════════ */
namespace GameObject {

void* getTransform(void* go) {
    return (go && g.go_getTransform) ? g.go_getTransform(go) : nullptr;
}

bool getActiveSelf(void* go) {
    return (go && g.go_getActiveSelf) ? g.go_getActiveSelf(go) : false;
}

bool getActiveInHierarchy(void* go) {
    return (go && g.go_getActiveInHierarchy) ? g.go_getActiveInHierarchy(go) : false;
}

void* find(const char* name) {
    /* Cần Il2CppString — sẽ resolve qua IL2CPP API nếu có */
    return nullptr; /* Placeholder — dùng FindObjectsOfType thay thế */
}

} /* GameObject */

/* ══ Object ═══════════════════════════════════════════════ */
namespace Object {

Il2CppArray* findObjectsOfType(void* systemType) {
    if (!systemType || !g.obj_findOfType) return nullptr;
    return (Il2CppArray*)g.obj_findOfType(systemType, false);
}

} /* Object */

/* ══ Screen ═══════════════════════════════════════════════ */
namespace Screen {

int getWidth() {
    return g.screen_getWidth ? g.screen_getWidth() : 0;
}

int getHeight() {
    return g.screen_getHeight ? g.screen_getHeight() : 0;
}

} /* Screen */

/* ══ CharacterController ══════════════════════════════════ */
namespace CharCtrl {

float getRadius(void* ctrl) {
    return (ctrl && g.cc_getRadius) ? g.cc_getRadius(ctrl) : 0;
}

float getHeight(void* ctrl) {
    return (ctrl && g.cc_getHeight) ? g.cc_getHeight(ctrl) : 0;
}

bool getIsGrounded(void* ctrl) {
    return (ctrl && g.cc_getIsGrounded) ? g.cc_getIsGrounded(ctrl) : false;
}

Vector3 getVelocity(void* ctrl) {
    Vector3 v = {0, 0, 0};
    if (ctrl && g.cc_getVelocity) g.cc_getVelocity(ctrl, &v);
    return v;
}

Vector3 getCenter(void* ctrl) {
    Vector3 c = {0, 0, 0};
    if (ctrl && g.cc_getCenter) g.cc_getCenter(ctrl, &c);
    return c;
}

} /* CharCtrl */

} /* namespace UnityEngine */
