#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#include <mutex>
#include <string>
#include <vector>

#include "esp.h"
#include "config.h"
#include "mwre/il2cpp.h"
#include "mwre/safe_mem.h"

namespace {
template <size_t N>
struct XorStr {
    char buf[N];
    constexpr XorStr(const char (&s)[N], uint8_t k) : buf{} {
        for (size_t i = 0; i < N; i++) buf[i] = (char)(s[i] ^ (uint8_t)(k + i * 7));
    }
};

template <size_t N>
static inline std::string Dec(const XorStr<N> &x, uint8_t k) {
    std::string s(N - 1, '\0');
    for (size_t i = 0; i < N - 1; i++) s[i] = (char)(x.buf[i] ^ (uint8_t)(k + i * 7));
    return s;
}
}

#define XS(str, key) ([]() -> std::string { \
    static constexpr auto enc = XorStr<sizeof(str)>(str, key); \
    return Dec(enc, key); \
}())

namespace Esp {

struct Rt {
    void *camK = nullptr;
    void *trK = nullptr;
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
};

static Rt R;
static bool g_running = false;
static bool g_inMatch = false;
static int g_vw = 0, g_vh = 0;

static std::mutex g_mtx;
static std::vector<Ent> g_ents;

static void *FindClass(const std::string &name, std::initializer_list<std::string> nss) {
    for (const auto &ns : nss) {
        void *k = il2c::Class(ns.c_str(), name.c_str());
        if (k) return k;
    }
    return nullptr;
}

template <typename T>
static T fn(void *klass, const std::string &name, int argc) {
    return (T)il2c::Method(klass, name.c_str(), argc);
}

static bool IsValidUnityObj(void *p) {
    if (!p) return false;
    void *klass = nullptr;
    if (!sm::ReadObj(p, 0x0, &klass) || !klass || !sm::CanRead(klass, 0x20)) return false;
    void *cachedPtr = nullptr;
    if (!sm::ReadObj(p, 0x10, &cachedPtr) || !cachedPtr) return false;
    return true;
}

static bool Setup() {
    if (R.ok) return true;
    if (!il2c::ApiOk()) return false;

    std::string ue = XS("UnityEngine", 0x31);
    R.camK  = il2c::Class(ue.c_str(), XS("Camera", 0x42).c_str());
    R.trK   = il2c::Class(ue.c_str(), XS("Transform", 0x53).c_str());
    R.compK = il2c::Class(ue.c_str(), XS("Component", 0x64).c_str());
    R.objK  = il2c::Class(ue.c_str(), XS("Object", 0x75).c_str());

    std::string ns1 = XS("WildWest.NetControllers", 0x29);
    std::string ns2 = XS("WildWest", 0x3A);
    std::string ns3 = XS("WildWest.Damage", 0x4B);

    R.plK  = FindClass(XS("NetPlayer", 0x5C), {ns1, ns2, ""});
    R.dmgK = FindClass(XS("DamageableBase", 0x6D), {"", ns1, ns2, ns3});

    if (!R.camK || !R.trK || !R.compK || !R.objK || !R.plK) return false;

    R.camMain = fn<void *(*)()>(R.camK, XS("get_main", 0x17), 0);
    if (!R.camMain) R.camMain = fn<void *(*)()>(R.camK, XS("get_current", 0x28), 0);
    R.w2s    = fn<Vec3 (*)(void *, Vec3)>(R.camK, XS("WorldToScreenPoint", 0x39), 1);
    R.pixelW = fn<int (*)(void *)>(R.camK, XS("get_pixelWidth", 0x4A), 0);
    R.pixelH = fn<int (*)(void *)>(R.camK, XS("get_pixelHeight", 0x5B), 0);

    R.getTr        = fn<void *(*)(void *)>(R.compK, XS("get_transform", 0x6C), 0);
    R.getComp      = fn<void *(*)(void *, void *)>(R.compK, XS("GetComponent", 0x7D), 1);
    R.getCompChild = fn<void *(*)(void *, void *, bool)>(R.compK, XS("GetComponentInChildren", 0x8E), 2);
    R.getPos       = fn<Vec3 (*)(void *)>(R.trK, XS("get_position", 0x9F), 0);
    R.findObj      = fn<void *(*)(void *)>(R.objK, XS("FindObjectsOfType", 0xA1), 1);

    R.getName = fn<void *(*)(void *)>(R.plK, XS("GetPlayerName", 0xB2), 0);
    R.getTeam = fn<void *(*)(void *)>(R.plK, XS("GetTeamId", 0xC3), 0);
    R.isAi    = fn<bool (*)(void *)>(R.plK, XS("IsAiPlayer", 0xD4), 0);
    R.isOwner = fn<bool (*)(void *)>(R.plK, XS("IsNetPlayerOwner", 0xE5), 0);

    if (R.dmgK) {
        R.isDead = fn<bool (*)(void *)>(R.dmgK, XS("CheckIsDead", 0xF6), 0);
        R.fHp    = il2c::FieldOffset(R.dmgK, XS("Health", 0x19).c_str());
        R.fMaxHp = il2c::FieldOffset(R.dmgK, XS("_initHealth", 0x2A).c_str());
        if (R.fHp == (size_t)-1) R.fHp = 0x8C;
        if (R.fMaxHp == (size_t)-1) R.fMaxHp = 0x90;
    }
    R.fTransform = il2c::FieldOffset(R.plK, XS("<mTransform>k__BackingField", 0x3B).c_str());
    if (R.fTransform == (size_t)-1) R.fTransform = 0x30;

    R.ok = R.camMain && R.w2s && R.findObj && R.getTr && R.getPos;
    return R.ok;
}

static void Publish(std::vector<Ent> &&v, bool inMatch, int w, int h) {
    std::lock_guard<std::mutex> lk(g_mtx);
    g_ents = std::move(v);
    g_inMatch = inMatch;
    if (w > 0) g_vw = w;
    if (h > 0) g_vh = h;
}

static void SampleNow() {
    if (!il2c::Resolve()) { Publish({}, false, 0, 0); return; }
    il2c::AttachThread();
    if (!Setup()) { Publish({}, false, 0, 0); return; }

    void *cam = R.camMain();
    if (!IsValidUnityObj(cam)) { Publish({}, false, 0, 0); return; }

    void *playerType = il2c::TypeObj(R.plK);
    if (!playerType) { Publish({}, false, 0, 0); return; }

    void *arr = R.findObj(playerType);
    int n = il2c::ArrLen(arr);
    bool inMatch = n > 1;

    Settings &S = Config::Get();
    if (!inMatch || !S.master) {
        Publish({}, inMatch, 0, 0);
        return;
    }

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
    if (IsValidUnityObj(camTr)) camPos = R.getPos(camTr);

    std::vector<Ent> out;
    out.reserve(n > 0 && n < 256 ? (size_t)n : 0);

    std::string selfTeam;
    bool haveSelfTeam = false;

    for (int i = 0; i < n; i++) {
        void *p = il2c::ArrAt(arr, i);
        if (!IsValidUnityObj(p)) continue;
        if (R.isOwner && !R.isOwner(p)) continue;
        if (R.getTeam) {
            void *ts = R.getTeam(p);
            if (ts) selfTeam = il2c::Str(ts);
        }
        haveSelfTeam = !selfTeam.empty();
        break;
    }

    void *dmgType = R.dmgK ? il2c::TypeObj(R.dmgK) : nullptr;

    for (int i = 0; i < n; i++) {
        void *p = il2c::ArrAt(arr, i);
        if (!IsValidUnityObj(p)) continue;

        bool isSelf = R.isOwner ? R.isOwner(p) : false;
        if (isSelf && !S.showSelf) continue;

        bool bot = R.isAi ? R.isAi(p) : false;
        if (bot && !S.bot) continue;

        std::string team;
        if (R.getTeam) {
            void *ts = R.getTeam(p);
            if (ts) team = il2c::Str(ts);
        }
        bool sameTeam = haveSelfTeam && !team.empty() && team == selfTeam;
        if (sameTeam && !isSelf && !S.team) continue;

        void *tr = nullptr;
        if (R.fTransform != (size_t)-1) sm::ReadObj(p, R.fTransform, &tr);
        if (!IsValidUnityObj(tr)) tr = R.getTr(p);
        if (!IsValidUnityObj(tr)) continue;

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
            void *ns = R.getName(p);
            if (ns) {
                std::string nm = il2c::Str(ns);
                if (nm.size() > 24) nm.resize(24);
                e.name = nm;
            }
        }
        if (e.name.empty()) e.name = bot ? "BOT" : "Player";

        if (R.dmgK && dmgType) {
            void *dmg = R.getCompChild ? R.getCompChild(p, dmgType, true) : nullptr;
            if (!IsValidUnityObj(dmg) && R.getComp) dmg = R.getComp(p, dmgType);
            if (IsValidUnityObj(dmg)) {
                float hp = -1, mx = -1;
                if (sm::ReadObj(dmg, R.fHp, &hp) && hp >= 0 && hp < 100000) e.hp = hp;
                if (sm::ReadObj(dmg, R.fMaxHp, &mx) && mx > 0 && mx < 100000) e.maxHp = mx;
                if (R.isDead && R.isDead(dmg)) e.dead = true;
            }
        }
        if (e.dead) continue;
        out.push_back(std::move(e));
    }

    Publish(std::move(out), inMatch, w, h);
}

}  // namespace Esp

@interface NSRunLoopScheduler : NSObject
- (void)fire:(NSTimer *)t;
@end

namespace Esp {

static void DriverTick();
static NSTimer *g_timer = nil;
static void ScheduleNext();

static void DriverTick() {
    @autoreleasepool {
        @try {
            SampleNow();
        } @catch (NSException *e) {
            (void)e;
        }
    }
    ScheduleNext();
}

static NSRunLoopScheduler *g_driver = nil;

static void ScheduleNext() {
    if (!g_running) return;
    Settings &S = Config::Get();
    bool active = S.master && InMatch();
    double base = active ? 0.18 : 2.10;
    double jitter = (double)arc4random_uniform(active ? 1600 : 12000) / 10000.0;
    NSTimeInterval iv = base + jitter;
    g_timer = [NSTimer scheduledTimerWithTimeInterval:iv
                                               target:g_driver
                                             selector:@selector(fire:)
                                             userInfo:nil
                                              repeats:NO];
    g_timer.tolerance = iv * 0.35;
    [NSRunLoop.mainRunLoop addTimer:g_timer forMode:NSRunLoopCommonModes];
}

void Start() {
    if (g_running) return;
    g_running = true;
    if (!g_driver) g_driver = [NSRunLoopScheduler new];
    ScheduleNext();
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

@implementation NSRunLoopScheduler
- (void)fire:(NSTimer *)t { (void)t; Esp::DriverTick(); }
@end