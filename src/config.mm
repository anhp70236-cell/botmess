// config.mm - luu cai dat bang NSUserDefaults (1 dictionary)
#import <Foundation/Foundation.h>
#include "config.h"

static NSString *const kKey = @"mw.cfg.v4";

namespace Config {

static Settings g_s;
static bool g_loaded = false;
static NSTimer *g_saveTimer = nil;

Settings &Get() {
    if (!g_loaded) Load();
    return g_s;
}

void Load() {
    g_loaded = true;
    NSDictionary *d = [NSUserDefaults.standardUserDefaults dictionaryForKey:kKey];
    if (!d || ![d isKindOfClass:NSDictionary.class]) {
        d = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"mw.cfg.v3"];
        if (!d || ![d isKindOfClass:NSDictionary.class]) return;
    }

#define RB(name) do { id o = d[@#name]; if ([o isKindOfClass:NSNumber.class]) g_s.name = [o boolValue]; } while (0)
#define RF(name) do { id o = d[@#name]; if ([o isKindOfClass:NSNumber.class]) g_s.name = [o floatValue]; } while (0)
    RB(master); RB(box); RB(name); RB(dist); RB(hp); RB(bot); RB(team);
    RB(showSelf); RB(line); RB(outlined); RB(fov);
    RF(maxDist); RF(minDist); RF(fontSize); RF(thick); RF(headOffset); RF(fovRadius);
    RF(menuX); RF(menuY); RB(menuVisible); RB(hideFab);
    RB(randomTiming); RB(screenShield); RB(panicTriple);
    RB(stealthHooks); RB(patchActk); RB(debugLog);
#undef RB
#undef RF

    // tuong thich ban cu (key "self")
    id old = d[@"self"];
    if ([old isKindOfClass:NSNumber.class] && !d[@"showSelf"]) g_s.showSelf = [old boolValue];
}

void Save() {
    NSDictionary *d = @{
        @"master": @(g_s.master), @"box": @(g_s.box), @"name": @(g_s.name),
        @"dist": @(g_s.dist), @"hp": @(g_s.hp), @"bot": @(g_s.bot),
        @"team": @(g_s.team), @"showSelf": @(g_s.showSelf), @"line": @(g_s.line),
        @"outlined": @(g_s.outlined), @"fov": @(g_s.fov),
        @"maxDist": @(g_s.maxDist), @"minDist": @(g_s.minDist),
        @"fontSize": @(g_s.fontSize), @"thick": @(g_s.thick),
        @"headOffset": @(g_s.headOffset), @"fovRadius": @(g_s.fovRadius),
        @"menuX": @(g_s.menuX), @"menuY": @(g_s.menuY),
        @"menuVisible": @(g_s.menuVisible), @"hideFab": @(g_s.hideFab),
        @"randomTiming": @(g_s.randomTiming), @"screenShield": @(g_s.screenShield),
        @"panicTriple": @(g_s.panicTriple), @"stealthHooks": @(g_s.stealthHooks),
        @"patchActk": @(g_s.patchActk), @"debugLog": @(g_s.debugLog),
    };
    [NSUserDefaults.standardUserDefaults setObject:d forKey:kKey];
}

void SaveSoon() {
    if (g_saveTimer) return;
    g_saveTimer = [NSTimer timerWithTimeInterval:0.5
                                         repeats:NO
                                           block:^(NSTimer *t) {
        g_saveTimer = nil;
        Save();
    }];
    [NSRunLoop.mainRunLoop addTimer:g_saveTimer forMode:NSRunLoopCommonModes];
}

void Reset() {
    g_s = Settings();
    Save();
}

}  // namespace Config
