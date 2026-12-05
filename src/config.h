// config.h - cai dat + luu tru (NSUserDefaults)
#pragma once

struct Settings {
    // ESP
    bool  master      = true;
    bool  box         = true;
    bool  name        = true;
    bool  dist        = true;
    bool  hp          = true;
    bool  bot         = true;    // hien bot (tag rieng)
    bool  team        = false;   // hien dong doi
    bool  showSelf    = false;   // hien chinh minh
    bool  line        = false;   // duong ke tu tam
    bool  outlined    = true;    // vien den de doc

    float maxDist     = 400.f;
    float minDist     = 0.f;
    float fontSize    = 11.f;
    float thick       = 1.5f;
    float headOffset  = 0.02f;
    bool  fov         = false;   // ve vong FOV (chi de canh)
    float fovRadius   = 240.f;

    // menu
    float menuX       = -1.f;
    float menuY       = -1.f;
    bool  menuVisible = true;
    bool  hideFab     = false;

    // stealth
    bool  randomTiming = true;   // jitter chu ky quet
    bool  screenShield = false;  // chan quay/chup (an overlay khi record)
    bool  panicTriple  = true;   // 3 ngon tay giu = an het
    bool  stealthHooks = false;  // hook libc an jailbreak (JB only, mac dinh TAT)
    bool  patchActk    = false;  // patch ACTk (mac dinh TAT - vao tran muot hon)
    bool  debugLog     = true;   // ghi log ra tmp/uge.log
};

namespace Config {
Settings& Get();
void Load();
void Save();
void SaveSoon();
void Reset();
}
