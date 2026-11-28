/*
 * unity_engine.h — ESP Locator
 * Wrapper gọi Unity Engine API thông qua IL2CPP runtime.
 * Camera, Transform, GameObject, Object — chỉ dùng cho ESP.
 */

#ifndef UNITY_ENGINE_H
#define UNITY_ENGINE_H

#include "il2cpp_api.h"
#include "math_utils.h"

namespace UnityEngine {

/* Khởi tạo — resolve tất cả Unity class + method cần thiết.
 * Gọi SAU khi IL2CPPBridge::initialize() thành công. */
bool initialize();
bool isReady();

/* ── Camera ───────────────────────────────────────────────────── */
namespace Camera {
    void*   getMain();                                     /* Camera.get_main() */
    float   getPixelWidth(void* camera);                   /* Camera.get_pixelWidth() */
    float   getPixelHeight(void* camera);                  /* Camera.get_pixelHeight() */
    Vector3 worldToScreenPoint(void* camera, Vector3 pos); /* Camera.WorldToScreenPoint(Vector3) */
    float   getFieldOfView(void* camera);                  /* Camera.get_fieldOfView() */
}

/* ── Transform ────────────────────────────────────────────────── */
namespace Transform {
    Vector3 getPosition(void* transform);                  /* Transform.get_position() */
}

/* ── Component ────────────────────────────────────────────────── */
namespace Component {
    void* getTransform(void* component);                   /* Component.get_transform() */
    void* getGameObject(void* component);                  /* Component.get_gameObject() */
}

/* ── GameObject ───────────────────────────────────────────────── */
namespace GameObject {
    void* getTransform(void* go);                          /* GameObject.get_transform() */
    bool  getActiveSelf(void* go);                         /* GameObject.get_activeSelf() */
}

/* ── Object ───────────────────────────────────────────────────── */
namespace Object {
    /* FindObjectsOfType(System.Type) → Il2CppArray* of objects */
    Il2CppArray* findObjectsOfType(Il2CppClass* klass);

    /* Lấy tên object (trả về C string tạm) */
    const char* getName(void* obj);
}

} /* namespace UnityEngine */

#endif /* UNITY_ENGINE_H */
