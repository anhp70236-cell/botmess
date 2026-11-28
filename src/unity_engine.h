/*
 * unity_engine.h — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Gọi Unity Engine API trực tiếp bằng offset (không cần IL2CPP runtime).
 */

#ifndef UNITY_ENGINE_H
#define UNITY_ENGINE_H

#include "math_utils.h"
#include <cstdint>

/* Forward declarations */
typedef struct Il2CppObject Il2CppObject;
typedef struct Il2CppArray  Il2CppArray;
typedef struct Il2CppClass  Il2CppClass;
typedef struct Il2CppString Il2CppString;

/* Il2CppArray layout */
struct Il2CppArray {
    void*     klass;
    void*     monitor;
    void*     bounds;
    uintptr_t max_length;
    /* void* vector[0] */
};

static inline void** il2cpp_array_addr(Il2CppArray* arr) {
    return (void**)((uint8_t*)arr + sizeof(Il2CppArray));
}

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
