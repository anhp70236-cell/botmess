/*
 * offsets.h — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════
 * Offset thực tế từ UnityFramework binary (arm64).
 * Lấy từ Mach-O native exports + XRefs (không dùng global-metadata).
 *
 * Target: MiniWorldRoyale v1.0.73 (com.vn.miniworldroyale.sparkgame)
 * Binary: UnityFramework.framework/UnityFramework
 */

#ifndef OFFSETS_H
#define OFFSETS_H

#include <cstdint>
#include <mach-o/dyld.h>
#include <dlfcn.h>
#include <cstring>

/* ══════════════════════════════════════════════════════════════ */
/*  Unity Engine ICall Offsets                                   */
/*  Đây là offset của các icall trong UnityFramework binary.     */
/*  Dùng trực tiếp — không cần resolve qua IL2CPP API.           */
/* ══════════════════════════════════════════════════════════════ */

namespace Offsets {

/* ── Camera ───────────────────────────────────────────────── */
namespace Camera {
    constexpr uintptr_t get_main                     = 0xC557AC;
    constexpr uintptr_t get_fieldOfView              = 0xC54EEC;
    constexpr uintptr_t get_pixelWidth               = 0xC554B4;
    constexpr uintptr_t get_pixelHeight              = 0xC554C8;
    constexpr uintptr_t WorldToScreenPoint_Injected  = 0xC55694;
    constexpr uintptr_t get_pixelRect_Injected       = 0xC5548C;
}

/* ── Transform ────────────────────────────────────────────── */
namespace Transform {
    constexpr uintptr_t get_position_Injected        = 0xC5AB58;
    constexpr uintptr_t get_localPosition_Injected   = 0xC5AB80;
}

/* ── Component ────────────────────────────────────────────── */
namespace Component {
    constexpr uintptr_t get_transform                = 0xC5985C;
    constexpr uintptr_t get_gameObject               = 0xC59870;
}

/* ── GameObject ───────────────────────────────────────────── */
namespace GameObject {
    constexpr uintptr_t get_transform                = 0xC599D8;
    constexpr uintptr_t get_activeSelf               = 0xC59A28;
    constexpr uintptr_t get_activeInHierarchy        = 0xC59A3C;
    constexpr uintptr_t get_tag                      = 0xC59A78;
    constexpr uintptr_t Find                         = 0xC59B2C;
}

/* ── Object ───────────────────────────────────────────────── */
namespace Object {
    constexpr uintptr_t FindObjectsOfType            = 0xC59D70;
    constexpr uintptr_t Destroy                      = 0xC59D48;
    constexpr uintptr_t ToString                     = 0xC59E24;
}

/* ── Screen ───────────────────────────────────────────────── */
namespace Screen {
    constexpr uintptr_t get_width                    = 0xC55DB0;
    constexpr uintptr_t get_height                   = 0xC55DC4;
}

/* ── CharacterController ──────────────────────────────────── */
namespace CharacterController {
    constexpr uintptr_t Move_Injected                = 0xD44230;
    constexpr uintptr_t get_velocity_Injected        = 0xD44244;
    constexpr uintptr_t get_isGrounded               = 0xD44258;
    constexpr uintptr_t get_radius                   = 0xD4426C;
    constexpr uintptr_t get_height                   = 0xD44294;
    constexpr uintptr_t get_center_Injected          = 0xD442BC;
}

/* ── Resources ────────────────────────────────────────────── */
namespace Resources {
    constexpr uintptr_t FindObjectsOfTypeAll         = 0xC59730;
}

/* ── Animator ─────────────────────────────────────────────── */
namespace Animator {
    constexpr uintptr_t GetBoneTransformInternal     = 0x8760F8;
}

/* ── Game Specific (from string refs) ─────────────────────── */
namespace Game {
    /* "PlayerStateConfig" */
    constexpr uintptr_t PlayerStateConfig_ref        = 0x30388;
    /* "Minifire/Player/Player State Config" */
    constexpr uintptr_t PlayerStateConfigPath_ref    = 0x303A4;
    /* "是否自动链接LocalPlayer" */
    constexpr uintptr_t AutoLinkLocalPlayer_ref      = 0x6941C;
    /* "Which player object the camera should track" */
    constexpr uintptr_t CameraTrackPlayer_ref        = 0x6B850;
}

} /* namespace Offsets */

/* ══════════════════════════════════════════════════════════════ */
/*  Runtime base address resolver                                */
/* ══════════════════════════════════════════════════════════════ */

static inline uintptr_t getUnityFrameworkBase() {
    static uintptr_t base = 0;
    if (base) return base;

    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char* name = _dyld_get_image_name(i);
        if (name && strstr(name, "UnityFramework")) {
            base = (uintptr_t)_dyld_get_image_header(i);
            return base;
        }
    }
    /* Fallback: dùng dlopen */
    void* handle = dlopen("UnityFramework.framework/UnityFramework", RTLD_NOLOAD);
    if (handle) {
        Dl_info info;
        if (dladdr(handle, &info)) {
            base = (uintptr_t)info.dli_fbase;
        }
        dlclose(handle);
    }
    return base;
}

/* Lấy function pointer từ offset */
template <typename T>
static inline T getFunc(uintptr_t offset) {
    uintptr_t base = getUnityFrameworkBase();
    if (!base) return nullptr;
    return reinterpret_cast<T>(base + offset);
}

#endif /* OFFSETS_H */
