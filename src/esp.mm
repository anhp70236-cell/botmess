// esp.mm - v1.1.0: doc-only, kiem tra tung con tro truoc khi goi managed code
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include <mutex>
#include <string>
#include <vector>

#include "esp.h"
#include "config.h"
#include "mwre/il2cpp.h"
#include "mwre/log.h"
#include "mwre/safe_mem.h"

namespace Esp {

// ------------------------------------------------------------------ ABI
struct Rt {
    void *camK = nullptr;
    void *trK = nullptr;
    void *goK = nullptr;
    void *compK = nullptr;
    void *objK = nullptr;
    void *plK = nullptr;
    void *dmgK = nullptr;

    void *(*camMain)() = nullptr;
    Vec3 (*w2s)(void *, Vec3) = nullptr;
    int (*pixelW)(void *) = nullptr;
    int (*pixelH)(void *) = nullptr;
    Vec3 (*getPos)(void *) = nullptr;
    void *(*getTr)(void *) = nullptr;
    void *(*getComp)(void *, void *) = nullptr;
    void *(*getCompChild)(void *, void *, bool) = nullptr;
    void *(*findObj)(void *) = nullptr;

    void *(*getName)(void *) = nullptr;
    void *(*getTeam)(void *) = nullptr;
    bool (*isAi)(void *) = nullptr;
    bool (*isOwner)(void *) = nullptr;
    bool (*isDead)(void *) = nullptr;

    size_t fHp = (size_t)-1;
    size_t fMaxHp = (size_t)-1;
    size_t fTransform = (size_t)-1;

    bool ok = false;
    bool logged = false;
};

static Rt R;
static bool g_running = false;
static bool g_inMatch = false;
static int g_vw = 0, g_vh = 0;

static std::mutex g_mtx;
static std::vector<Ent> g_ents;

static void *FindClass(const char *name, std::initializer_list<const char *> nss) {
    for (const char *ns : nss) {
        void *k = il2c::Class(ns, name);
        if (k) return k;
    }
    return nullptr;
}

template <typename T>
static T fn(void *klass, const char *name, int argc) {
    return (T)il2c::Method(klass, name, argc);
}

static bool Setup() {
    if (R.ok) return true;
    if (!il2c::ApiOk()) return false;

    R.camK = il2c::Class("UnityEngine", "Camera");
    R.trK = il2c::Class("UnityEngine", "Transform");
    R.compK = il2c::Class("UnityEngine", "Component");
    R.objK = il2c::Class("UnityEngine", "Object");
    R.plK = FindClass("NetPlayer", {"WildWest.NetControllers", "WildWest", ""});
    R.dmgK = FindClass("DamageableBase", {"", "WildWest.NetControllers", "WildWest", "WildWest.Damage"});

    if (!R.camK || !R.trK || !R.compK || !R.objK || !R.plK) {
        if (!R.logged) {
            R.logged = true;
            mwlog("esp:setup missing cam=%p tr=%p comp=%p obj=%p player=%p dmg=%p",
                  R.camK, R.trK, R.compK, R.objK, R.plK, R.dmgK);
        }
        return false;
    }

    R.camMain = fn<void *(*)()>(R.camK, "get_main", 0);
    if (!R.camMain) R.camMain = fn<void *(*)()>(R.camK, "get_current", 0);
    R.w2s = fn<Vec3 (*)(void *, Vec3)>(R.camK, "WorldToScreenPoint", 1);
    R.pixelW = fn<int (*)(void *)>(R.camK, "get_pixelWidth", 0);
    R.pixelH = fn<int (*)(void *)>(R.camK, "get_pixelHeight", 0);

    R.getTr = fn<void *(*)(void *)>(R.compK, "get_transform", 0);
    R.getComp = fn<void *(*)(void *, void *)>(R.compK, "GetComponent", 1);
    R.getCompChild = fn<void *(*)(void *, void *, bool)>(R.compK, "GetComponentInChildren", 2);
    R.getPos = fn<Vec3 (*)(void *)>(R.trK, "get_position", 0);
    R.findObj = fn<void *(*)(void *)>(R.objK, "FindObjectsOfType", 1);

    R.getName = fn<void *(*)(void *)>(R.plK, "GetPlayerName", 0);
    R.getTeam = fn<void *(*)(void *)>(R.plK, "GetTeamId", 0);
    R.isAi = fn<bool (*)(void *)>(R.plK, "IsAiPlayer", 0);
    R.isOwner = fn<bool (*)(void *)>(R.plK, "IsNetPlayerOwner", 0);

    if (R.dmgK) {
        R.isDead = fn<bool (*)(void *)>(R.dmgK, "CheckIsDead", 0);
        R.fHp = il2c::FieldOffset(R.dmgK, "Health");
        R.fMaxHp = il2c::FieldOffset(R.dmgK, "_initHealth");
        if (R.fHp == (size_t)-1) R.fHp = 0x8C;
        if (R.fMaxHp == (size_t)-1) R.fMaxHp = 0x90;
    }
    R.fTransform = il2c::FieldOffset(R.plK, "<mTransform>k__BackingField");
    if (R.fTransform == (size_t)-1) R.fTransform = 0x30;

    R.ok = R.camMain && R.w2s && R.findObj && R.getTr && R.getPos;
    mwlog("esp:setup ok=%d cam=%d w2s=%d find=%d name=%d team=%d ai=%d own=%d hp=%zu ftr=%zu",
          (int)R.ok, R.camMain != nullptr, R.w2s != nullptr, R.findObj != nullptr,
          R.getName != nullptr, R.getTeam != nullptr, R.isAi != nullptr,
          R.isOwner != nullptr, R.fHp, R.fTransform);
    return R.ok;
}

// ------------------------------------------------------------------ sample
static void Publish(std::vector<Ent> &&v, bool inMatch, int w, int h) {
    std::lock_guard<std::mutex> lk(g_mtx);
    g_ents = std::move(v);
    g_inMatch = inMatch;
    if (w > 0) g_vw = w;
    if (h > 0) g_vh = h;
}

static bool LooksLikeObj(void *p) {
    void *klass = nullptr;
    return sm::ReadObj(p, 0x0, &klass) && klass && sm::CanRead(klass, 0x20);
}

static void SampleNow() {
    Settings &S = Config::Get();
    if (!S.master) { Publish({}, false, 0, 0); return; }
    if (!il2c::Resolve() || !Setup()) { Publish({}, false, 0, 0); return; }

    void *cam = R.camMain();
    if (!cam) { Publish({}, false, 0, 0); return; }

    int w = R.pixelW ? R.pixelW(cam) : 0;
    int h = R.pixelH ? R.pixelH(cam) : 0;
    if (w <= 0 || h <= 0) {
        CGRect b = UIScreen.mainScreen.bounds;
        CGFloat sc = UIScreen.mainScreen.scale;
        w = (int)(b.size.width * sc);
        h = (int)(b.size.height * sc);
    }
    if (w <= 0 || h <= 0) return;

    Vec3 camPos{0, 0, 0};
    void *camTr = R.getTr(cam);
    if (camTr) camPos = R.getPos(camTr);

    void *playerType = il2c::TypeObj(R.plK);
    if (!playerType) { Publish({}, false, w, h); return; }

    void *arr = R.findObj(playerType);
    int n = il2c::ArrLen(arr);

    std::vector<Ent> out;
    out.reserve(n > 0 && n < 512 ? (size_t)n : 0);

    std::string selfTeam;
    bool haveSelfTeam = false;

    // pass 1: tim team cua chinh minh
    for (int i = 0; i < n; i++) {
        void *p = il2c::ArrAt(arr, i);
        if (!p || !LooksLikeObj(p)) continue;
        if (R.isOwner && !R.isOwner(p)) continue;
        if (R.getTeam) selfTeam = il2c::Str(R.getTeam(p));
        haveSelfTeam = !selfTeam.empty();
        break;
    }

    void *dmgType = R.dmgK ? il2c::TypeObj(R.dmgK) : nullptr;

    for (int i = 0; i < n; i++) {
        void *p = il2c::ArrAt(arr, i);
        if (!p || !LooksLikeObj(p)) continue;

        bool isSelf = R.isOwner ? R.isOwner(p) : false;
        if (isSelf && !S.showSelf) continue;

        bool bot = R.isAi ? R.isAi(p) : false;
        if (bot && !S.bot) continue;

        std::string team;
        if (R.getTeam) team = il2c::Str(R.getTeam(p));
        bool sameTeam = haveSelfTeam && !team.empty() && team == selfTeam;
        if (sameTeam && !isSelf && !S.team) continue;

        void *tr = R.getTr(p);
        if (!tr && R.fTransform != (size_t)-1) sm::ReadObj(p, R.fTransform, &tr);
        if (!tr) continue;

        Vec3 wp = R.getPos(tr);
        float dist = Len3D(wp - camPos);
        if (dist < S.minDist || dist > S.maxDist) continue;

        Vec3 sp = R.w2s(cam, wp);
        if (sp.z <= 0.01f) continue;
        if (sp.x < -80 || sp.y < -80 || sp.x > w + 80 || sp.y > h + 80) continue;

        Vec3 hpW = wp + Vec3{0.f, 1.78f, 0.f};
        Vec3 spHead = R.w2s(cam, hpW);
        if (spHead.z <= 0.01f) spHead = sp;

        Ent e;
        // Unity: goc duoi trai -> UIKit: goc tren trai
        e.screen = Vec2{sp.x, (float)h - sp.y};
        e.feet = e.screen;
        e.head = Vec2{spHead.x, (float)h - spHead.y};
        if (e.head.y > e.feet.y - 6.f) e.head.y = e.feet.y - 6.f;
        e.dist = dist;
        e.bot = bot;
        e.isSelf = isSelf;
        e.team = team;
        e.sameTeam = sameTeam;
        if (R.getName) {
            std::string nm = il2c::Str(R.getName(p));
            if (nm.size() > 24) nm.resize(24);
            e.name = nm;
        }
        if (e.name.empty()) e.name = bot ? "BOT" : "Player";

        if (R.dmgK && dmgType) {
            void *dmg = R.getCompChild ? R.getCompChild(p, dmgType, true) : nullptr;
            if (!dmg && R.getComp) dmg = R.getComp(p, dmgType);
            if (dmg && LooksLikeObj(dmg)) {
                float hp = -1, mx = -1;
                if (sm::ReadObj(dmg, R.fHp, &hp) && hp >= 0 && hp < 100000) e.hp = hp;
                if (sm::ReadObj(dmg, R.fMaxHp, &mx) && mx > 0 && mx < 100000) e.maxHp = mx;
                if (R.isDead && R.isDead(dmg)) e.dead = true;
            }
        }
        if (e.dead) continue;
        out.push_back(std::move(e));
    }

    bool inMatch = n > 1;
    Publish(std::move(out), inMatch, w, h);
}

}  // namespace Esp  (pause: ObjC class phai khai bao o global scope)

@interface MWEspDriver : NSObject
- (void)fire:(NSTimer *)t;
@end

namespace Esp {

static void DriverTick();

// ------------------------------------------------------------------ timer
static NSTimer *g_timer = nil;

static void ScheduleNext();

static void DriverTick() {
    @autoreleasepool {
        @try {
            SampleNow();
        } @catch (NSException *e) {
            mwlog("esp:exception %s", e.reason.UTF8String ?: "?");
        }
    }
    ScheduleNext();
}

static MWEspDriver *g_driver = nil;

static void ScheduleNext() {
    if (!g_running) return;
    Settings &S = Config::Get();
    double base = 0.12;
    double jitter = S.randomTiming ? ((double)(arc4random_uniform(700) / 10000.0)) : 0.0;
    NSTimeInterval iv = base + jitter;
    g_timer = [NSTimer scheduledTimerWithTimeInterval:iv
                                               target:g_driver
                                             selector:@selector(fire:)
                                             userInfo:nil
                                              repeats:NO];
    g_timer.tolerance = iv * 0.25;
    [NSRunLoop.mainRunLoop addTimer:g_timer forMode:NSRunLoopCommonModes];
}

void Start() {
    if (g_running) return;
    g_running = true;
    if (!g_driver) g_driver = [MWEspDriver new];
    il2c::Resolve();
    ScheduleNext();
    mwlog("esp:start");
}

void Stop() {
    g_running = false;
    [g_timer invalidate];
    g_timer = nil;
    Publish({}, false, 0, 0);
}

bool Running() { return g_running; }
bool Ready() { return R.ok; }
bool InGame() { return InMatch(); }
bool InMatch() {
    std::lock_guard<std::mutex> lk(g_mtx);
    return g_inMatch;
}
int ViewW() {
    std::lock_guard<std::mutex> lk(g_mtx);
    return g_vw > 0 ? g_vw : (int)(UIScreen.mainScreen.bounds.size.width * UIScreen.mainScreen.scale);
}
int ViewH() {
    std::lock_guard<std::mutex> lk(g_mtx);
    return g_vh > 0 ? g_vh : (int)(UIScreen.mainScreen.bounds.size.height * UIScreen.mainScreen.scale);
}
std::vector<Ent> Snapshot() {
    std::lock_guard<std::mutex> lk(g_mtx);
    return g_ents;
}

}  // namespace Esp

@implementation MWEspDriver
- (void)fire:(NSTimer *)t { Esp::DriverTick(); }
@end
