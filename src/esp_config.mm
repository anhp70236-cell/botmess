/*
 * esp_config.mm — ESP Locator
 * Load cấu hình ESP từ JSON file.
 */

#import "esp_config.h"
#import <Foundation/Foundation.h>
#import <os/log.h>
#import <cstring>

static os_log_t cfgLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Config");
    return l;
}

/* ── Defaults ─────────────────────────────────────────────────── */
ESPConfig ESPConfig::defaults() {
    ESPConfig c = {};

    /* Target — mặc định thử nhiều class phổ biến */
    strlcpy(c.targetClassName, "Player", sizeof(c.targetClassName));
    strlcpy(c.targetNamespace, "", sizeof(c.targetNamespace));
    strlcpy(c.targetAssembly,  "Assembly-CSharp", sizeof(c.targetAssembly));

    /* Màu hộp: xanh lá neon */
    c.boxColorR = 0.0f;
    c.boxColorG = 1.0f;
    c.boxColorB = 0.0f;
    c.boxColorA = 1.0f;

    /* Drawing */
    c.lineWidth       = 2.0f;
    c.characterHeight = 2.0f;
    c.boxWidthRatio   = 0.6f;
    c.maxDistance      = 300.0f;
    c.showDistance     = true;
    c.showName         = false;
    c.fontSize         = 12.0f;
    c.snaplineWidth    = 0.0f;   /* tắt mặc định */

    /* Scan */
    c.scanInterval = 0.2f;      /* 200ms = 5 lần/giây quét objects */
    c.maxEntities  = 64;

    return c;
}

/* ── Config file path ─────────────────────────────────────────── */
static char g_configPath[512] = {};

const char* ESPConfigLoader::configPath() {
    if (g_configPath[0] == 0) {
        NSString* docs = [NSSearchPathForDirectoriesInDomains(
            NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        snprintf(g_configPath, sizeof(g_configPath),
                 "%s/esp_config.json", [docs UTF8String]);
    }
    return g_configPath;
}

/* ── Tiện ích đọc giá trị từ NSDictionary ─────────────────────── */
static float readFloat(NSDictionary* d, NSString* key, float def) {
    id v = d[key];
    return v ? [v floatValue] : def;
}
static int readInt(NSDictionary* d, NSString* key, int def) {
    id v = d[key];
    return v ? [v intValue] : def;
}
static bool readBool(NSDictionary* d, NSString* key, bool def) {
    id v = d[key];
    return v ? [v boolValue] : def;
}
static void readStr(NSDictionary* d, NSString* key, char* buf, size_t sz, const char* def) {
    id v = d[key];
    NSString* s = [v isKindOfClass:[NSString class]] ? v : nil;
    strlcpy(buf, s ? [s UTF8String] : def, sz);
}

/* ── Load ─────────────────────────────────────────────────────── */
ESPConfig ESPConfigLoader::load() {
    ESPConfig c = ESPConfig::defaults();
    const char* path = configPath();

    NSData* data = [NSData dataWithContentsOfFile:@(path)];
    if (!data) {
        os_log_info(cfgLog(), "No config at %{public}s — using defaults", path);

        /* Ghi file defaults cho user chỉnh sửa */
        @autoreleasepool {
            NSDictionary* defs = @{
                @"targetClassName" : @(c.targetClassName),
                @"targetNamespace" : @(c.targetNamespace),
                @"targetAssembly"  : @(c.targetAssembly),
                @"boxColorR"       : @(c.boxColorR),
                @"boxColorG"       : @(c.boxColorG),
                @"boxColorB"       : @(c.boxColorB),
                @"boxColorA"       : @(c.boxColorA),
                @"lineWidth"       : @(c.lineWidth),
                @"characterHeight" : @(c.characterHeight),
                @"boxWidthRatio"   : @(c.boxWidthRatio),
                @"maxDistance"     : @(c.maxDistance),
                @"showDistance"     : @(c.showDistance),
                @"showName"        : @(c.showName),
                @"fontSize"        : @(c.fontSize),
                @"snaplineWidth"   : @(c.snaplineWidth),
                @"scanInterval"    : @(c.scanInterval),
                @"maxEntities"     : @(c.maxEntities),
            };
            NSData* json = [NSJSONSerialization dataWithJSONObject:defs
                            options:NSJSONWritingPrettyPrinted error:nil];
            [json writeToFile:@(path) atomically:YES];
        }
        return c;
    }

    NSError* err = nil;
    NSDictionary* d = [NSJSONSerialization JSONObjectWithData:data options:0 error:&err];
    if (!d || err) {
        os_log_error(cfgLog(), "Config parse error — using defaults");
        return c;
    }

    readStr(d, @"targetClassName", c.targetClassName, sizeof(c.targetClassName), "Player");
    readStr(d, @"targetNamespace", c.targetNamespace, sizeof(c.targetNamespace), "");
    readStr(d, @"targetAssembly",  c.targetAssembly,  sizeof(c.targetAssembly),  "Assembly-CSharp");

    c.boxColorR       = readFloat(d, @"boxColorR",       c.boxColorR);
    c.boxColorG       = readFloat(d, @"boxColorG",       c.boxColorG);
    c.boxColorB       = readFloat(d, @"boxColorB",       c.boxColorB);
    c.boxColorA       = readFloat(d, @"boxColorA",       c.boxColorA);
    c.lineWidth       = readFloat(d, @"lineWidth",       c.lineWidth);
    c.characterHeight = readFloat(d, @"characterHeight", c.characterHeight);
    c.boxWidthRatio   = readFloat(d, @"boxWidthRatio",   c.boxWidthRatio);
    c.maxDistance      = readFloat(d, @"maxDistance",     c.maxDistance);
    c.showDistance     = readBool(d,  @"showDistance",    c.showDistance);
    c.showName         = readBool(d,  @"showName",       c.showName);
    c.fontSize         = readFloat(d, @"fontSize",       c.fontSize);
    c.snaplineWidth    = readFloat(d, @"snaplineWidth",   c.snaplineWidth);
    c.scanInterval    = readFloat(d, @"scanInterval",    c.scanInterval);
    c.maxEntities     = readInt(d,   @"maxEntities",     c.maxEntities);

    os_log_info(cfgLog(), "Config loaded — target: %{public}s.%{public}s",
                c.targetNamespace, c.targetClassName);
    return c;
}
