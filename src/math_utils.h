/*
 * math_utils.h — ESP Locator
 * Vector / Matrix math utilities for World-to-Screen projection.
 * Chỉ chứa toán cơ bản, không phụ thuộc framework nào.
 */

#ifndef MATH_UTILS_H
#define MATH_UTILS_H

#include <cmath>

struct Vector2 {
    float x, y;
    Vector2() : x(0), y(0) {}
    Vector2(float x, float y) : x(x), y(y) {}
};

struct Vector3 {
    float x, y, z;
    Vector3() : x(0), y(0), z(0) {}
    Vector3(float x, float y, float z) : x(x), y(y), z(z) {}

    Vector3 operator+(const Vector3& o) const { return {x + o.x, y + o.y, z + o.z}; }
    Vector3 operator-(const Vector3& o) const { return {x - o.x, y - o.y, z - o.z}; }
    Vector3 operator*(float s) const { return {x * s, y * s, z * s}; }

    float magnitude()  const { return sqrtf(x*x + y*y + z*z); }
    float sqrMagnitude() const { return x*x + y*y + z*z; }
    float distance(const Vector3& o) const { return (*this - o).magnitude(); }

    static Vector3 zero() { return {0, 0, 0}; }
};

struct Matrix4x4 {
    float m[4][4];
};

/*
 * WorldToScreen — dùng view-projection matrix thủ công.
 * Dự phòng nếu không gọi được Camera.WorldToScreenPoint qua IL2CPP.
 */
inline bool WorldToScreenManual(const Vector3& world, const Matrix4x4& vp,
                                float screenW, float screenH, Vector2& out) {
    float w = vp.m[0][3] * world.x + vp.m[1][3] * world.y +
              vp.m[2][3] * world.z + vp.m[3][3];
    if (w < 0.001f) return false;

    float invW = 1.0f / w;
    float x = (vp.m[0][0] * world.x + vp.m[1][0] * world.y +
               vp.m[2][0] * world.z + vp.m[3][0]) * invW;
    float y = (vp.m[0][1] * world.x + vp.m[1][1] * world.y +
               vp.m[2][1] * world.z + vp.m[3][1]) * invW;

    out.x = (screenW * 0.5f) * (1.0f + x);
    out.y = (screenH * 0.5f) * (1.0f - y);
    return true;
}

#endif /* MATH_UTILS_H */
