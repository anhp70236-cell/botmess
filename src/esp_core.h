#pragma once
#import "stealth.h"
#import <UIKit/UIKit.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <stdint.h>
#import <stddef.h>
#import <string.h>
#import <math.h>
#include <vector>
static constexpr uintptr_t OFF_CAMERA_GET_MAIN    = 0x6B9E098;
static constexpr uintptr_t OFF_WORLD_TO_SCREEN    = 0x6B9D8E0;
static constexpr uintptr_t OFF_GET_ALL_PLAYERS    = 0x3A0A800;
static constexpr uintptr_t OFF_PLAYER_GET_POS     = 0x390CD34;
static constexpr uintptr_t OFF_PLAYER_GET_HEAD    = 0x390D1D8;
static constexpr uintptr_t OFF_PLAYER_CHECK_DEAD  = 0x390D714;
static constexpr uintptr_t OFF_PLAYER_IS_TEAMMATE = 0x390E388;
static constexpr uintptr_t OFF_FIELD_MAX_HP       = 0x14;
static constexpr uintptr_t OFF_FIELD_HP           = 0x18;
struct MWRVec3 { float x, y, z; };
struct MWRPlayerBox { float x, y, w, h, headX, headY, dist; int hp, maxHp; };
struct MWRConfig { bool espMaster = true; bool espBox = true; bool espLine = true; bool espHp = true; bool espDist = true; };
static MWRConfig g_MwrCfg;
template <typename T> static inline bool MWRRead(uintptr_t addr, T* out) { if (addr < 0x100000000ULL || addr > 0x7FFFFFFFFFULL || !out) return false; vm_size_t sz = sizeof(T); return (vm_read_overwrite(mach_task_self(), (vm_address_t)addr, sizeof(T), (vm_address_t)out, &sz) == KERN_SUCCESS && sz == sizeof(T)); }
static inline bool MWRIsValidObj(uintptr_t obj) { uintptr_t k = 0; return MWRRead(obj, &k) && k >= 0x100000000ULL && k <= 0x7FFFFFFFFFULL; }
static inline bool MWRIsValidUnityObj(uintptr_t obj) { uintptr_t c = 0; return MWRIsValidObj(obj) && MWRRead(obj + 0x10, &c) && c >= 0x100000000ULL && c <= 0x7FFFFFFFFFULL; }
static inline uintptr_t MWRGetUnityBase() { static uintptr_t b = 0; if (b) return b; char t[] = {85,110,105,116,121,70,114,97,109,101,119,111,114,107,0}; uint32_t n = _dyld_image_count(); for (uint32_t i = 0; i < n; i++) { const char* s = _dyld_get_image_name(i); if (s && strstr(s, t)) { b = (uintptr_t)_dyld_get_image_header(i); return b; } } return 0; }
static inline bool MWRProject(uintptr_t base, uintptr_t cam, MWRVec3 pos, CGPoint* outPt, float* outZ, CGSize scr) { if (!outPt || !MWRIsValidUnityObj(cam)) return false; auto fn = (MWRVec3 (*)(void*, MWRVec3))(base + OFF_WORLD_TO_SCREEN); MWRVec3 sc = fn((void*)cam, pos); if (sc.z <= 0.1f || isnan(sc.x) || isnan(sc.y) || isinf(sc.x) || isinf(sc.y)) return false; CGFloat scale = [UIScreen mainScreen].nativeScale; if (scale <= 0.0) scale = 1.0; CGFloat sx = sc.x, sy = sc.y; if (sx > scr.width * 1.15 || sy > scr.height * 1.15) { sx /= scale; sy /= scale; } CGFloat px = sx, py = scr.height - sy; if (px < -150.0 || px > scr.width + 150.0 || py < -150.0 || py > scr.height + 150.0) return false; outPt->x = px; outPt->y = py; if (outZ) *outZ = sc.z; return true; }
static inline void MWRCollectPlayers(CGSize scr, std::vector<MWRPlayerBox>& out) { out.clear(); if (!MWRShouldSampleFrame()) return; if (!g_MwrCfg.espMaster || scr.width < 100.0 || scr.height < 100.0) return; uintptr_t base = MWRGetUnityBase(); if (!base) return; uint32_t p = 0; if (!MWRRead(base + OFF_CAMERA_GET_MAIN, &p) || !MWRRead(base + OFF_GET_ALL_PLAYERS, &p)) return; uintptr_t cam = ((uintptr_t (*)())(base + OFF_CAMERA_GET_MAIN))(); if (!MWRIsValidUnityObj(cam)) return; uintptr_t listPtr = ((uintptr_t (*)())(base + OFF_GET_ALL_PLAYERS))(); if (!MWRIsValidObj(listPtr)) return; uintptr_t arr = 0; int32_t cnt = 0; uint32_t maxL = 0; if (MWRRead(listPtr + 0x10, &arr) && MWRRead(listPtr + 0x18, &cnt) && MWRIsValidObj(arr) && MWRRead(arr + 0x18, &maxL) && cnt > 0 && cnt <= (int32_t)maxL && cnt <= 150) {} else if (MWRRead(listPtr + 0x18, &maxL) && maxL > 0 && maxL <= 150) { arr = listPtr; cnt = (int32_t)maxL; } else { return; } auto fnDead = (bool (*)(void*))(base + OFF_PLAYER_CHECK_DEAD); auto fnPos = (MWRVec3 (*)(void*))(base + OFF_PLAYER_GET_POS); auto fnHead = (MWRVec3 (*)(void*))(base + OFF_PLAYER_GET_HEAD); for (int32_t i = 0; i < cnt; i++) { uintptr_t pl = 0; if (!MWRRead(arr + 0x20 + ((uintptr_t)i * sizeof(uintptr_t)), &pl) || !MWRIsValidObj(pl)) continue; int32_t hp = 0, mhp = 0; MWRRead(pl + OFF_FIELD_HP, &hp); MWRRead(pl + OFF_FIELD_MAX_HP, &mhp); if (mhp > 0 && hp <= 0) continue; if (fnDead((void*)pl)) continue; MWRVec3 ft = fnPos((void*)pl); if (isnan(ft.x) || isnan(ft.y) || isnan(ft.z) || (fabsf(ft.x) < 0.001f && fabsf(ft.y) < 0.001f && fabsf(ft.z) < 0.001f)) continue; MWRVec3 hd = fnHead((void*)pl); if (isnan(hd.x) || isnan(hd.y) || isnan(hd.z) || hd.y <= ft.y) { hd = ft; hd.y += 1.75f; } CGPoint sF, sH; float zD = 0.0f; if (!MWRProject(base, cam, ft, &sF, &zD, scr) || !MWRProject(base, cam, hd, &sH, nullptr, scr)) continue; float bh = (float)fabs(sF.y - sH.y); if (bh < 6.0f || bh > (float)scr.height * 1.4f) continue; float bw = bh * 0.52f; out.push_back({(float)sH.x - bw * 0.5f, (float)sH.y, bw, bh, (float)sH.x, (float)sH.y, zD, hp, mhp}); } }

