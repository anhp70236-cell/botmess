/*
 * unity_engine.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Gọi Unity Engine API trực tiếp bằng offset từ UnityFramework binary.
 * Anti-crash: validate mọi function pointer trước khi gọi.
 */

#import "unity_engine.h"
#import "offsets.h"
#import <Foundation/Foundation.h>
#import <os/log.h>
#import <mach/vm_map.h>
#import <mach/mach.h>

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
typedef void    (*fn_void_obj_outv3)(void*, Vector3*);
typedef void    (*fn_void_obj_v3_outv3)(void*, Vector3*, Vector3*);
typedef void*   (*fn_find_type)(void*, bool);

/* ── Kiểm tra address hợp lệ (readable) ──────────────────── */
static bool isReadable(void *addr) {
    if (!addr) return false;
    vm_address_t address = (vm_address_t)addr;
    vm_size_t size = 0;
    vm_region_basic_info_data_64_t info;
    mach_msg_type_number_t infoCount = VM_REGION_BASIC_INFO_COUNT_64;
    mach_port_t object;
    kern_return_t kr = vm_region_64(mach_task_self(), &address, &size,
        VM_REGION_BASIC_INFO_64, (vm_region_info_t)&info, &infoCount, &object);
    if (kr != KERN_SUCCESS) return false;
    return (info.protection & VM_PROT_READ) && (info.protection & VM_PROT_EXECUTE);
}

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

/* ── Safe resolve — validate trước khi lưu ───────────────── */
template <typename T>
static T safeGetFunc(uintptr_t offset, const char* name) {
    T ptr = getFunc<T>(offset);
    if (ptr && isReadable((void*)ptr)) {
        os_log_info(uLog(), "  ✓ %{public}s @ 0x%lx", name, (unsigned long)offset);
        return ptr;
    }
    os_log_error(uLog(), "  ✗ %{public}s @ 0x%lx — INVALID", name, (unsigned long)offset);
    return nullptr;
}

namespace UnityEngine {

bool initialize() {
    if (g_ready) return true;

    uintptr_t base = getUnityFrameworkBase();
    if (!base) {
        os_log_error(uLog(), "UnityFramework base not found!");
        return false;
    }
    os_log_info(uLog(), "UnityFramework base: 0x%lx", (unsigned long)base);

    /* Camera (critical) */
    g.cam_getMain        = safeGetFunc<fn_void_void>(Offsets::Camera::get_main, "Camera.get_main");
    g.cam_getPixelWidth  = safeGetFunc<fn_float_obj>(Offsets::Camera::get_pixelWidth, "Camera.get_pixelWidth");
    g.cam_getPixelHeight = safeGetFunc<fn_float_obj>(Offsets::Camera::get_pixelHeight, "Camera.get_pixelHeight");
    g.cam_getFov         = safeGetFunc<fn_float_obj>(Offsets::Camera::get_fieldOfView, "Camera.get_fov");
    g.cam_w2s_injected   = safeGetFunc<fn_void_obj_v3_outv3>(Offsets::Camera::WorldToScreenPoint_Injected, "Camera.W2S");

    /* Transform (critical) */
    g.tf_getPos_injected      = safeGetFunc<fn_void_obj_outv3>(Offsets::Transform::get_position_Injected, "Transform.get_pos");
    g.tf_getLocalPos_injected = safeGetFunc<fn_void_obj_outv3>(Offsets::Transform::get_localPosition_Injected, "Transform.get_localPos");

    /* Component (critical) */
    g.comp_getTransform  = safeGetFunc<fn_ptr_obj>(Offsets::Component::get_transform, "Component.get_transform");
    g.comp_getGameObject = safeGetFunc<fn_ptr_obj>(Offsets::Component::get_gameObject, "Component.get_gameObject");

    /* GameObject */
    g.go_getTransform       = safeGetFunc<fn_ptr_obj>(Offsets::GameObject::get_transform, "GO.get_transform");
    g.go_getActiveSelf      = safeGetFunc<fn_bool_obj>(Offsets::GameObject::get_activeSelf, "GO.get_activeSelf");
    g.go_getActiveInHierarchy = safeGetFunc<fn_bool_obj>(Offsets::GameObject::get_activeInHierarchy, "GO.get_activeHierarchy");

    /* Object */
    g.obj_findOfType = safeGetFunc<fn_find_type>(Offsets::Object::FindObjectsOfType, "Object.FindOfType");

    /* Screen */
    g.screen_getWidth  = safeGetFunc<fn_int_void>(Offsets::Screen::get_width, "Screen.get_width");
    g.screen_getHeight = safeGetFunc<fn_int_void>(Offsets::Screen::get_height, "Screen.get_height");

    /* CharacterController (optional) */
    g.cc_getRadius    = safeGetFunc<fn_float_obj>(Offsets::CharacterController::get_radius, "CC.get_radius");
    g.cc_getHeight    = safeGetFunc<fn_float_obj>(Offsets::CharacterController::get_height, "CC.get_height");
    g.cc_getIsGrounded = safeGetFunc<fn_bool_obj>(Offsets::CharacterController::get_isGrounded, "CC.get_isGrounded");
    g.cc_getVelocity  = safeGetFunc<fn_void_obj_outv3>(Offsets::CharacterController::get_velocity_Injected, "CC.get_velocity");
    g.cc_getCenter    = safeGetFunc<fn_void_obj_outv3>(Offsets::CharacterController::get_center_Injected, "CC.get_center");

    /* Chỉ cần Camera.get_main + Transform.get_position + Component.get_transform */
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

/* ══ Camera (mỗi call đều check null + @try/@catch) ══════ */
namespace Camera {

void* getMain() {
    if (!g.cam_getMain) return nullptr;
    @try {
        return g.cam_getMain();
    } @catch (NSException *e) { return nullptr; }
}

float getPixelWidth(void* cam) {
    if (!cam || !g.cam_getPixelWidth) return 0;
    @try { return g.cam_getPixelWidth(cam); }
    @catch (NSException *e) { return 0; }
}

float getPixelHeight(void* cam) {
    if (!cam || !g.cam_getPixelHeight) return 0;
    @try { return g.cam_getPixelHeight(cam); }
    @catch (NSException *e) { return 0; }
}

float getFieldOfView(void* cam) {
    if (!cam || !g.cam_getFov) return 60.0f;
    @try { return g.cam_getFov(cam); }
    @catch (NSException *e) { return 60.0f; }
}

Vector3 worldToScreenPoint(void* cam, Vector3 worldPos) {
    Vector3 result = {0, 0, 0};
    if (!cam || !g.cam_w2s_injected) return result;
    @try { g.cam_w2s_injected(cam, &worldPos, &result); }
    @catch (NSException *e) { /* return zero */ }
    return result;
}

} /* Camera */

/* ══ Transform ════════════════════════════════════════════ */
namespace Transform {

Vector3 getPosition(void* tf) {
    Vector3 pos = {0, 0, 0};
    if (!tf || !g.tf_getPos_injected) return pos;
    @try { g.tf_getPos_injected(tf, &pos); }
    @catch (NSException *e) { /* return zero */ }
    return pos;
}

Vector3 getLocalPosition(void* tf) {
    Vector3 pos = {0, 0, 0};
    if (!tf || !g.tf_getLocalPos_injected) return pos;
    @try { g.tf_getLocalPos_injected(tf, &pos); }
    @catch (NSException *e) { /* return zero */ }
    return pos;
}

} /* Transform */

/* ══ Component ════════════════════════════════════════════ */
namespace Component {

void* getTransform(void* comp) {
    if (!comp || !g.comp_getTransform) return nullptr;
    @try { return g.comp_getTransform(comp); }
    @catch (NSException *e) { return nullptr; }
}

void* getGameObject(void* comp) {
    if (!comp || !g.comp_getGameObject) return nullptr;
    @try { return g.comp_getGameObject(comp); }
    @catch (NSException *e) { return nullptr; }
}

} /* Component */

/* ══ GameObject ═══════════════════════════════════════════ */
namespace GameObject {

void* getTransform(void* go) {
    if (!go || !g.go_getTransform) return nullptr;
    @try { return g.go_getTransform(go); }
    @catch (NSException *e) { return nullptr; }
}

bool getActiveSelf(void* go) {
    if (!go || !g.go_getActiveSelf) return false;
    @try { return g.go_getActiveSelf(go); }
    @catch (NSException *e) { return false; }
}

bool getActiveInHierarchy(void* go) {
    if (!go || !g.go_getActiveInHierarchy) return false;
    @try { return g.go_getActiveInHierarchy(go); }
    @catch (NSException *e) { return false; }
}

void* find(const char* name) {
    return nullptr; /* Placeholder — dùng FindObjectsOfType */
}

} /* GameObject */

/* ══ Object ═══════════════════════════════════════════════ */
namespace Object {

Il2CppArray* findObjectsOfType(void* systemType) {
    if (!systemType || !g.obj_findOfType) return nullptr;
    @try { return (Il2CppArray*)g.obj_findOfType(systemType, false); }
    @catch (NSException *e) { return nullptr; }
}

} /* Object */

/* ══ Screen ═══════════════════════════════════════════════ */
namespace Screen {

int getWidth() {
    if (!g.screen_getWidth) return 0;
    @try { return g.screen_getWidth(); }
    @catch (NSException *e) { return 0; }
}

int getHeight() {
    if (!g.screen_getHeight) return 0;
    @try { return g.screen_getHeight(); }
    @catch (NSException *e) { return 0; }
}

} /* Screen */

/* ══ CharacterController ══════════════════════════════════ */
namespace CharCtrl {

float getRadius(void* ctrl) {
    if (!ctrl || !g.cc_getRadius) return 0;
    @try { return g.cc_getRadius(ctrl); }
    @catch (NSException *e) { return 0; }
}

float getHeight(void* ctrl) {
    if (!ctrl || !g.cc_getHeight) return 0;
    @try { return g.cc_getHeight(ctrl); }
    @catch (NSException *e) { return 0; }
}

bool getIsGrounded(void* ctrl) {
    if (!ctrl || !g.cc_getIsGrounded) return false;
    @try { return g.cc_getIsGrounded(ctrl); }
    @catch (NSException *e) { return false; }
}

Vector3 getVelocity(void* ctrl) {
    Vector3 v = {0, 0, 0};
    if (!ctrl || !g.cc_getVelocity) return v;
    @try { g.cc_getVelocity(ctrl, &v); }
    @catch (NSException *e) { /* return zero */ }
    return v;
}

Vector3 getCenter(void* ctrl) {
    Vector3 c = {0, 0, 0};
    if (!ctrl || !g.cc_getCenter) return c;
    @try { g.cc_getCenter(ctrl, &c); }
    @catch (NSException *e) { /* return zero */ }
    return c;
}

} /* CharCtrl */

} /* namespace UnityEngine */
