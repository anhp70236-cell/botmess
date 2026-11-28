/*
 * unity_engine.h — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Gọi Unity Engine API trực tiếp bằng offset (không cần IL2CPP runtime).
 */

#ifndef UNITY_ENGINE_H
#define UNITY_ENGINE_H

#include "math_utils.h"
#include "il2cpp_api.h"

namespace UnityEngine {

/* Khởi tạo — resolve tất cả function pointers từ offsets */
bool initialize();
bool isReady();

/* ── Camera ─────────────────────────────────────────────── */
namespace Camera {
    void*   getMain();
    float   getPixelWidth(void* cam);
    float   getPixelHeight(void* cam);
    float   getFieldOfView(void* cam);
    Vector3 worldToScreenPoint(void* cam, Vector3 worldPos);
}

/* ── Transform ──────────────────────────────────────────── */
namespace Transform {
    Vector3 getPosition(void* tf);
    Vector3 getLocalPosition(void* tf);
}

/* ── Component ──────────────────────────────────────────── */
namespace Component {
    void* getTransform(void* comp);
    void* getGameObject(void* comp);
}

/* ── GameObject ─────────────────────────────────────────── */
namespace GameObject {
    void* getTransform(void* go);
    bool  getActiveSelf(void* go);
    bool  getActiveInHierarchy(void* go);
    void* find(const char* name);
}

/* ── Object ─────────────────────────────────────────────── */
namespace Object {
    Il2CppArray* findObjectsOfType(void* systemType);
}

/* ── Screen ─────────────────────────────────────────────── */
namespace Screen {
    int getWidth();
    int getHeight();
}

/* ── CharacterController ────────────────────────────────── */
namespace CharCtrl {
    float   getRadius(void* ctrl);
    float   getHeight(void* ctrl);
    bool    getIsGrounded(void* ctrl);
    Vector3 getVelocity(void* ctrl);
    Vector3 getCenter(void* ctrl);
}

} /* namespace UnityEngine */

#endif /* UNITY_ENGINE_H */
