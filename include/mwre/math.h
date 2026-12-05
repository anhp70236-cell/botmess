// math.h — Vector3/Vector2 toi gian, dung cho project 3D -> 2D
#pragma once
#include <cmath>

struct Vec3 { float x, y, z; };
struct Vec2 { float x, y; };

static inline Vec3 operator+(Vec3 a, Vec3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static inline Vec3 operator-(Vec3 a, Vec3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static inline Vec3 operator*(Vec3 a, float s)  { return {a.x * s, a.y * s, a.z * s}; }

static inline float Len2D(Vec3 a) { return std::sqrt(a.x * a.x + a.z * a.z); }
static inline float Len3D(Vec3 a) { return std::sqrt(a.x * a.x + a.y * a.y + a.z * a.z); }

// Tranh trung ten voi `struct Rect` cua MacTypes.h (iOS SDK) -> dung MWRect
struct MWRect { float x, y, w, h; };

static inline bool RectContains(MWRect r, float px, float py) {
    return px >= r.x && px <= r.x + r.w && py >= r.y && py <= r.y + r.h;
}
