/*
 * bypass.h — KeyBypass v3.0 (Complete Rewrite)
 * ═══════════════════════════════════════════════════
 * v3.0: Viết lại hoàn toàn — 7 lớp bypass:
 *   1. Network interception — patch MỌI JSON response (không chỉ auth URLs)
 *   2. UIView protection — chặn setHidden/setAlpha/removeFromSuperview
 *   3. Runtime method swizzle — patch MỌI bool method trên non-system classes
 *   4. NSUserDefaults — fake stored auth state
 *   5. UIAlertController — auto-dismiss key dialogs
 *   6. NSURLSession — wrap completion handlers
 *   7. Menu finder — tìm và force-show menu views
 */

#ifndef BYPASS_H
#define BYPASS_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>
#import <dlfcn.h>
#import <cstring>

#pragma mark - ═══ Logging ═══

static inline os_log_t _bp_log(void) {
    static os_log_t l = nil;
    static dispatch_once_t t;
    dispatch_once(&t, ^{ l = os_log_create("com.keybypass", "Core"); });
    return l;
}

#define BPLOG(fmt, ...) os_log_info(_bp_log(), fmt, ##__VA_ARGS__)
#define BPERR(fmt, ...) os_log_error(_bp_log(), fmt, ##__VA_ARGS__)

#pragma mark - ═══ Swizzle Utilities ═══

static inline IMP bp_swizzle_instance(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;
    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NULL;
    IMP origImp = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (class_addMethod(cls, sel, newImp, types)) return origImp;
    method_setImplementation(method, newImp);
    return origImp;
}

static inline IMP bp_swizzle_class_method(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;
    Class meta = object_getClass(cls);
    Method method = class_getInstanceMethod(meta, sel);
    if (!method) return NULL;
    IMP origImp = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);
    if (class_addMethod(meta, sel, newImp, types)) return origImp;
    method_setImplementation(method, newImp);
    return origImp;
}

#pragma mark - ═══ System Class Detection ═══

static inline BOOL bp_isSystemClass(const char *name) {
    if (!name || name[0] == '_' || name[0] == '\0') return YES;
    // Các prefix framework hệ thống
    static const char *prefixes[] = {
        "NS","UI","CA","CG","CF","CI","CL","MK","AV","SK","SC","GK","WK",
        "PK","HK","CN","EK","MP","AP","AS","AT","SF","SW","UN","VS","XC",
        "OS_","MT","GC","AF","CT","CM","GL","IO","MD","ML","NW","PH","PS",
        "QL","SL","TN","VN","CS","DM","FP","HC","IC","LA","LI","MC","NE",
        "RA","SP","ST","TI","VS","DP","BP","Web","web","_T",
        NULL
    };
    for (int i = 0; prefixes[i]; i++) {
        size_t len = strlen(prefixes[i]);
        if (strncmp(name, prefixes[i], len) == 0) return YES;
    }
    // Lọc thêm KeyBypass
    if (strstr(name, "KeyBypass")) return YES;
    return NO;
}

#pragma mark - ═══ Key/Auth Pattern Matching ═══

static inline BOOL bp_matchesKeyPattern(NSString *text) {
    if (!text || text.length == 0) return NO;
    NSString *lower = [text lowercaseString];
    static NSArray<NSString*> *patterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        patterns = @[
            @"enter key", @"input key", @"license key", @"activation key",
            @"enter code", @"serial number", @"register key", @"verify key",
            @"validate key", @"unlock key", @"redeem code", @"access key",
            @"key expired", @"invalid key", @"wrong key", @"enter password",
            @"activation code", @"product key",
            @"invalid auth", @"auth response", @"auth failed",
            @"authentication failed", @"invalid response",
            @"unauthorized", @"not authorized", @"access denied",
            @"verification failed", @"license expired",
            @"key not found", @"key invalid", @"invalid token",
            @"server denied", @"login failed", @"auth error",
            @"nhập key", @"nhập mã", @"kích hoạt", @"xác minh",
            @"đăng ký", @"mã kích hoạt", @"nhập code", @"nhập pass",
            @"vui lòng nhập", @"mật khẩu", @"xác thực",
            @"输入密钥", @"激活码", @"验证码", @"注册码",
            @"解锁码", @"卡密", @"兑换码", @"授权码",
            @"install dns", @"install profile", @"dns profile",
            @"device id", @"hwid", @"subscription", @"premium"
        ];
    });
    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

static inline BOOL bp_isSafeHost(NSString *urlString) {
    if (!urlString) return NO;
    NSString *lower = [urlString lowercaseString];
    static NSArray<NSString*> *safeHosts;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        safeHosts = @[
            @"apple.com", @"icloud.com", @"google.com", @"googleapis.com",
            @"gstatic.com", @"facebook.com", @"fbcdn.net",
            @"unity3d.com", @"unity.com", @"unityads.unity3d.com",
            @"appsflyer.com", @"adjust.com", @"firebase",
            @"crashlytics.com", @"amplitude.com", @"mixpanel.com",
            @"sentry.io", @"bugsnag.com", @"gameanalytics.com",
            @"admob.com", @"doubleclick.net", @"mopub.com",
            @"branch.io", @"segment.com", @"flurry.com"
        ];
    });
    for (NSString *safe in safeHosts) {
        if ([lower containsString:safe]) return YES;
    }
    return NO;
}

static inline BOOL bp_isVerifyURL(NSString *urlString) {
    if (!urlString || urlString.length == 0) return NO;
    if (bp_isSafeHost(urlString)) return NO;
    NSString *lower = [urlString lowercaseString];
    static NSArray<NSString*> *verifyPatterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        verifyPatterns = @[
            @"/verify", @"/check_key", @"/checkkey", @"/check-key",
            @"/auth", @"/license", @"/activate", @"/validate",
            @"/login", @"/register", @"/hwid", @"/device_check",
            @"/serial", @"/key", @"/premium", @"/vip",
            @"/subscribe", @"/unlock", @"/redeem", @"/token",
            @"verify.php", @"check.php", @"auth.php", @"key.php",
            @"license.php", @"activate.php", @"login.php",
            @"api/v1", @"api/v2", @"api/check", @"api/key",
            @"api/auth", @"api/verify", @"api/license",
            @"pastebin", @"raw", @"paste", @"hastebin", @"ghostbin",
            @"rentry", @"textbin"
        ];
    });
    for (NSString *p in verifyPatterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

static inline BOOL bp_isKeyDefaultsKey(NSString *key) {
    if (!key || key.length < 3) return NO;
    NSString *lower = [key lowercaseString];
    // Lọc system keys
    if ([lower hasPrefix:@"com.apple."] || [lower hasPrefix:@"apple"] ||
        [lower hasPrefix:@"ns"]  || [lower hasPrefix:@"webkit"] ||
        [lower hasPrefix:@"ck"]  || [lower hasPrefix:@"pk"]  ||
        [lower hasPrefix:@"sdk"] || [lower hasPrefix:@"firebase"] ||
        [lower hasPrefix:@"google/"] || [lower hasPrefix:@"fb_"] ||
        [lower hasPrefix:@"_"]   || [lower hasPrefix:@"gid_"] ||
        [lower hasPrefix:@"inapp"] || [lower hasPrefix:@"iap_"]) {
        return NO;
    }
    static NSSet<NSString*> *exactKeys;
    static dispatch_once_t t1;
    dispatch_once(&t1, ^{
        exactKeys = [[NSSet alloc] initWithArray:@[
            @"keyvalid", @"isactivated", @"isverified", @"islicensed",
            @"ispremium", @"isvip", @"isunlocked", @"keystatus",
            @"verified", @"activated", @"licensed", @"premium",
            @"vip", @"unlocked", @"authorized", @"authenticated"
        ]];
    });
    if ([exactKeys containsObject:lower]) return YES;
    static NSArray<NSString*> *subPatterns;
    static dispatch_once_t t2;
    dispatch_once(&t2, ^{
        subPatterns = @[
            @"license_valid", @"key_verified", @"key_valid", @"auth_valid",
            @"hwid_match", @"hwid_verified", @"device_verified",
            @"is_activated", @"is_verified", @"is_licensed", @"is_premium",
            @"is_vip", @"has_key", @"key_status", @"license_key",
            @"access_token", @"auth_token", @"user_key", @"saved_key",
            @"cached_key", @"subscription_active", @"purchase_verified"
        ];
    });
    for (NSString *p in subPatterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

#pragma mark - ═══ JSON Auth Patching ═══

/*
 * THAY ĐỔI LỚN v3.0:
 * Không còn yêu cầu bp_isAuthResponse() (phải có CÙNG auth key + failure value).
 * Giờ patch BẤT KỲ dictionary nào có key chứa auth-related words.
 * An toàn hơn vì chỉ sửa VALUE, giữ nguyên KEY structure.
 */

static inline BOOL bp_hasAuthKeys(NSDictionary *dict) {
    if (!dict || dict.count == 0 || dict.count > 100) return NO;
    for (NSString *key in dict) {
        if (![key isKindOfClass:[NSString class]]) continue;
        NSString *kl = [key lowercaseString];
        if ([kl isEqualToString:@"verified"]  || [kl isEqualToString:@"activated"] ||
            [kl isEqualToString:@"licensed"]  || [kl isEqualToString:@"authorized"] ||
            [kl isEqualToString:@"valid"]     || [kl isEqualToString:@"success"] ||
            [kl isEqualToString:@"status"]    || [kl isEqualToString:@"premium"] ||
            [kl isEqualToString:@"vip"]       || [kl isEqualToString:@"enabled"] ||
            [kl isEqualToString:@"active"]    || [kl isEqualToString:@"unlocked"] ||
            [kl containsString:@"auth"]  || [kl containsString:@"license"] ||
            [kl containsString:@"verify"]|| [kl containsString:@"hwid"] ||
            [kl containsString:@"key_valid"] || [kl containsString:@"activate"] ||
            [kl containsString:@"logged"] || [kl containsString:@"access"]) {
            return YES;
        }
    }
    return NO;
}

static inline void bp_patchAuthDict(NSMutableDictionary *dict) {
    for (NSString *key in dict.allKeys) {
        if (![key isKindOfClass:[NSString class]]) continue;
        NSString *kl = [key lowercaseString];
        id value = dict[key];

        // Patch nested dictionaries
        if ([value isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *nested = [(NSDictionary *)value mutableCopy];
            bp_patchAuthDict(nested);
            dict[key] = nested;
            continue;
        }

        // Boolean success fields → YES/true
        if ([kl isEqualToString:@"success"]   || [kl isEqualToString:@"verified"] ||
            [kl isEqualToString:@"activated"]  || [kl isEqualToString:@"valid"]    ||
            [kl isEqualToString:@"licensed"]   || [kl isEqualToString:@"authorized"] ||
            [kl isEqualToString:@"premium"]    || [kl isEqualToString:@"vip"]      ||
            [kl isEqualToString:@"ok"]         || [kl isEqualToString:@"active"]   ||
            [kl isEqualToString:@"enabled"]    || [kl isEqualToString:@"unlocked"] ||
            [kl isEqualToString:@"logged_in"]  || [kl isEqualToString:@"access"]   ||
            [kl containsString:@"result"]      || [kl containsString:@"is_valid"]  ||
            [kl containsString:@"is_active"]   || [kl containsString:@"is_auth"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"true" : @YES;
            continue;
        }
        // Error/failure fields → NO/false
        if ([kl isEqualToString:@"error"] || [kl isEqualToString:@"expired"] ||
            [kl isEqualToString:@"banned"]|| [kl isEqualToString:@"failed"] ||
            [kl isEqualToString:@"blocked"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"false" : @NO;
            continue;
        }
        // Status field → "success"
        if ([kl isEqualToString:@"status"] || [kl isEqualToString:@"state"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"success" : @1;
            continue;
        }
        // Code field → 200
        if ([kl isEqualToString:@"code"] || [kl isEqualToString:@"statuscode"] ||
            [kl isEqualToString:@"status_code"]) {
            dict[key] = @200;
            continue;
        }
        // Message → OK
        if ([kl isEqualToString:@"message"] || [kl isEqualToString:@"msg"]) {
            if ([value isKindOfClass:[NSString class]]) {
                NSString *vl = [(NSString *)value lowercaseString];
                if ([vl containsString:@"invalid"] || [vl containsString:@"error"] ||
                    [vl containsString:@"failed"]  || [vl containsString:@"denied"] ||
                    [vl containsString:@"wrong"]   || [vl containsString:@"bad"]) {
                    dict[key] = @"OK";
                }
            }
            continue;
        }
        // Expire → future
        if ([kl containsString:@"expir"] || [kl containsString:@"expire"] ||
            [kl containsString:@"until"]) {
            dict[key] = [value isKindOfClass:[NSString class]]
                ? @"2099-12-31T23:59:59Z" : @4102444799;
            continue;
        }
        // General string values containing failure words → "valid"
        if ([value isKindOfClass:[NSString class]]) {
            NSString *vl = [(NSString *)value lowercaseString];
            if ([vl containsString:@"invalid"] || [vl containsString:@"unauthorized"] ||
                [vl containsString:@"banned"]  || [vl containsString:@"expired"] ||
                [vl containsString:@"denied"]  || [vl containsString:@"failed"]) {
                dict[key] = @"valid";
            }
        }
    }
}

#pragma mark - ═══ Namespace ═══

namespace KeyBypass {
    bool initialize(void);

    // Phase 1: Immediate hooks (trong constructor)
    void hookJSONParsing(void);
    void hookNSURLSession(void);
    void hookUserDefaults(void);

    // Phase 2: UI hooks (sau khi app ready)
    void hookUIAlertController(void);
    void hookUIViewProtection(void);

    // Phase 3: Runtime + Menu
    void scanAndPatchRuntime(void);
    void startMenuFinder(void);
}

#endif /* BYPASS_H */
