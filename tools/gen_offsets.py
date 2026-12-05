#!/usr/bin/env python3
"""
gen_offsets.py — sinh header offset C++ tu file dump IL2CPP.

Dung:
    python3 tools/gen_offsets.py /path/offsets_all.txt -o include/mwre/offsets_fallback.h

Dump format (5 cot, phan cach ' | '):
    Assembly | Class | Kind | Signature | Offset

Kind = METHOD  -> Offset la RVA (base=0, tuc la offset tu image base luc load)
Kind = FIELD   -> Offset la offset tu dau object (da tinh ca 16 byte header)
"""
import argparse
import re
import sys

# (hang_so_C, class, kind, signature_chinh_xac)
WANTED = [
    # --- Unity core: camera / object / transform ---
    ("OFF_CAMERA_GET_MAIN",          "UnityEngine.Camera",     "METHOD", "static UnityEngine.Camera get_main()"),
    ("OFF_CAMERA_W2S",               "UnityEngine.Camera",     "METHOD", "UnityEngine.Vector3 WorldToScreenPoint(UnityEngine.Vector3 position)"),
    ("OFF_CAMERA_PIXEL_W",           "UnityEngine.Camera",     "METHOD", "int get_pixelWidth()"),
    ("OFF_CAMERA_PIXEL_H",           "UnityEngine.Camera",     "METHOD", "int get_pixelHeight()"),
    ("OFF_COMPONENT_GET_TRANSFORM",  "UnityEngine.Component",  "METHOD", "UnityEngine.Transform get_transform()"),
    ("OFF_COMPONENT_GET_GO",         "UnityEngine.Component",  "METHOD", "UnityEngine.GameObject get_gameObject()"),
    ("OFF_COMPONENT_GETCOMPONENT",   "UnityEngine.Component",  "METHOD", "UnityEngine.Component GetComponent(System.Type type)"),
    ("OFF_TRANSFORM_GET_POSITION",   "UnityEngine.Transform",  "METHOD", "UnityEngine.Vector3 get_position()"),
    ("OFF_COMPONENT_GETCOMP_INCHILD", "UnityEngine.Component",  "METHOD", "UnityEngine.Component GetComponentInChildren(System.Type t, bool includeInactive)"),
    ("OFF_RENDERER_BOUNDS_INJ",      "UnityEngine.Renderer",   "METHOD", "void get_bounds_Injected(UnityEngine.Bounds ret)"),
    ("FLD_BOUNDS_CENTER",            "UnityEngine.Bounds",     "FIELD",  "UnityEngine.Vector3 m_Center"),
    ("FLD_BOUNDS_EXTENTS",           "UnityEngine.Bounds",     "FIELD",  "UnityEngine.Vector3 m_Extents"),
    ("OFF_OBJECT_FIND_BYTYPE",       "UnityEngine.Object",     "METHOD", "static UnityEngine.Object[] FindObjectsOfType(System.Type type)"),

    # --- NetPlayer (MonoBehaviour, anchor chinh de enumerate player) ---
    ("FLD_NETPLAYER_MTRANSFORM",     "NetPlayerBase",          "FIELD",  "UnityEngine.Transform <mTransform>k__BackingField"),
    ("FLD_NETPLAYER_GAMEOBJ",        "NetPlayerBase",          "FIELD",  "UnityEngine.GameObject <mGameObj>k__BackingField"),
    ("FLD_NETPLAYER_UID",            "NetPlayerBase",          "FIELD",  "string <mUserId>k__BackingField"),
    ("FLD_NETPLAYER_DESTROY",        "NetPlayerBase",          "FIELD",  "bool isDestory"),
    ("FLD_NETPLAYER_DESPAWNED",      "WildWest.NetControllers.NetPlayer", "FIELD", "bool isDespawned"),

    ("MTH_NETPLAYER_GET_NAME",       "WildWest.NetControllers.NetPlayer", "METHOD", "string GetPlayerName()"),
    ("MTH_NETPLAYER_IS_AI",          "WildWest.NetControllers.NetPlayer", "METHOD", "bool IsAiPlayer()"),
    ("MTH_NETPLAYER_GET_TEAM",       "WildWest.NetControllers.NetPlayer", "METHOD", "string GetTeamId()"),
    ("MTH_NETPLAYER_GET_NETID",      "WildWest.NetControllers.NetPlayer", "METHOD", "ushort GetNetPlayerId()"),
    ("MTH_NETPLAYER_IS_OWNER",       "WildWest.NetControllers.NetPlayer", "METHOD", "bool IsNetPlayerOwner()"),
    ("MTH_NETPLAYER_GET_TRANSFORM",  "WildWest.NetControllers.NetPlayer", "METHOD", "UnityEngine.Transform GetNetTransform()"),
    ("MTH_NETPLAYER_GET_STATUS",     "NetPlayerBase",          "METHOD", "WildWest.NetControllers.PlayerStatus GetPlayerStatues()"),

    # --- Máu ---
    ("FLD_DMG_HEALTH",               "DamageableBase",         "FIELD",  "float Health"),
    ("FLD_DMG_MAXHEALTH",            "DamageableBase",         "FIELD",  "float _initHealth"),
    ("FLD_DMG_ID",                   "DamageableBase",         "FIELD",  "int Id"),
    ("MTH_DMG_IS_DEAD",              "DamageableBase",         "METHOD", "bool CheckIsDead()"),
    ("MTH_DMG_OWNER_TRANSFORM",      "DamageableBase",         "METHOD", "UnityEngine.Transform GetOwnerTransform()"),

    # --- ACTk detectors (de vo hieu hoa) ---
    ("MTH_ACTK_INJECTION_START",     "CodeStage.AntiCheat.Detectors.InjectionDetector",     "METHOD", "static void StartDetection()"),
    ("MTH_ACTK_INJECTION_START2",    "CodeStage.AntiCheat.Detectors.InjectionDetector",     "METHOD", "static void StartDetection(System.Action<string> callback)"),
    ("MTH_ACTK_INJECTION_STOP",      "CodeStage.AntiCheat.Detectors.InjectionDetector",     "METHOD", "static void StopDetection()"),
    ("MTH_ACTK_WALLHACK_START",      "CodeStage.AntiCheat.Detectors.WallHackDetector",      "METHOD", "static CodeStage.AntiCheat.Detectors.WallHackDetector StartDetection()"),
    ("MTH_ACTK_WALLHACK_STOP",       "CodeStage.AntiCheat.Detectors.WallHackDetector",      "METHOD", "static void StopDetection()"),
    ("MTH_ACTK_OBSCURED_START",      "CodeStage.AntiCheat.Detectors.ObscuredCheatingDetector","METHOD", "static CodeStage.AntiCheat.Detectors.ObscuredCheatingDetector StartDetection()"),
    ("MTH_ACTK_OBSCURED_STOP",       "CodeStage.AntiCheat.Detectors.ObscuredCheatingDetector","METHOD", "static void StopDetection()"),
    ("MTH_ACTK_SPEEDHACK_START",     "CodeStage.AntiCheat.Detectors.SpeedHackDetector",     "METHOD", "static CodeStage.AntiCheat.Detectors.SpeedHackDetector StartDetection()"),
    ("MTH_ACTK_SPEEDHACK_STOP",      "CodeStage.AntiCheat.Detectors.SpeedHackDetector",     "METHOD", "static void StopDetection()"),
    ("MTH_ACTK_TIME_START",          "CodeStage.AntiCheat.Detectors.TimeCheatingDetector",  "METHOD", "static CodeStage.AntiCheat.Detectors.TimeCheatingDetector StartDetection(CodeStage.AntiCheat.Detectors.TimeCheatingDetector.TimeCheatingDetectorEventHandler cheatCheckedEventHandler)"),
    ("MTH_ACTK_TIME_STOP",           "CodeStage.AntiCheat.Detectors.TimeCheatingDetector",  "METHOD", "static void StopDetection()"),

    # --- AntiCheat noi bo cua game ---
    # --- ACTk: diem chan trung tam (shared generic code cho ca 5 detector) ---
    ("MTH_ACTK_ONCHEAT_SHARED",      "CodeStage.AntiCheat.Detectors.ACTkDetectorBase<CodeStage.AntiCheat.Detectors.InjectionDetector>", "GENERIC_INSTANCE", "OnCheatingDetected"),
    ("MTH_ACTK_INVOKE_EVENT",        "CodeStage.AntiCheat.Detectors.ACTkDetectorBase<CodeStage.AntiCheat.Detectors.InjectionDetector>", "GENERIC_INSTANCE", "InvokeCheatingDetectedEvent"),

    # --- AntiCheat noi bo cua game ---
    ("MTH_ACM_ON_BATTLE_UPDATE",     "AntiCheatMgr",           "METHOD", "static void OnBattleUpdate()"),
    ("MTH_ACM_REPORT_INTERVAL",      "AntiCheatMgr",           "FIELD",  "static float reportClienStatusInterval"),
    ("MTH_ACM_FLY_CHECK",            "AntiCheatMgr",           "FIELD",  "static bool enableFlyCheckModel"),
]


KINDS = ("METHOD", "FIELD", "GENERIC_INSTANCE")


def parse(path):
    """Tra ve dict (class, kind, signature) -> offset int."""
    table = {}
    pat = re.compile(r"^(.*?) \| (.*?) \| (METHOD|FIELD|GENERIC_INSTANCE) \| (.*?) \| (0x[0-9A-Fa-f]+)$")
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            m = pat.match(line)
            if not m:
                continue
            _, cls, kind, sig, off = m.groups()
            key = (cls.strip(), kind, sig.strip())
            if key not in table:            # giu ban ghi dau tien
                table[key] = int(off, 16)
    return table


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump", nargs="+")
    ap.add_argument("-o", "--out", default="include/mwre/offsets_fallback.h")
    a = ap.parse_args()

    table = {}
    for d in a.dump:
        for k, v in parse(d).items():
            table.setdefault(k, v)
    lines, missing = [], []

    for const, cls, kind, sig in WANTED:
        val = table.get((cls, kind, sig))
        if val is None:
            missing.append(f"{const}  ({cls} :: {sig})")
            continue
        lines.append(f"static constexpr uint64_t {const} = 0x{val:X}ULL;")

    hdr = f"""// AUTO-GENERATED by tools/gen_offsets.py — KHONG SUA TAY.
// Nguon: {', '.join(x.split('/')[-1] for x in a.dump)}
// Target: MiniWorldRoyale 1.0.74 arm64 (dump base = 0, RVA = file offset).
//
// METHOD offset = RVA tu image base  ->  con tro thuc = image_base + rva
// FIELD  offset = offset tu dau object (da gom 16 byte Il2CppObject header)
#pragma once
#include <cstdint>

namespace mwre {{ namespace off {{

{chr(10).join(lines)}

}} // namespace off
}} // namespace mwre
"""
    with open(a.out, "w", encoding="utf-8") as f:
        f.write(hdr)

    print(f"[+] wrote {a.out}  ({len(lines)}/{len(WANTED)} symbols)")
    if missing:
        print("[!] thieu:")
        for m in missing:
            print("    -", m)
        sys.exit(2)


if __name__ == "__main__":
    main()
