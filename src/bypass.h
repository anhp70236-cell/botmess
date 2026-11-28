/*
 * bypass.h — KeyBypass v2.1 (Fixed)
 * ═══════════════════════════════════════════════════
 * Header: logging, swizzle, pattern matching, auth response patching.
 *
 * v2.1 Changes:
 *   - Bỏ NSURLProtocol (gây "Invalid auth response")
 *   - Thêm bp_isAuthResponse / bp_patchAuthDict (hook JSON parsing)
 *   - Thêm patterns: "invalid auth", "auth response", v.v.
 */

#ifndef BYPASS_H
#define BYPASS_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <os/log.h>
#import <dlfcn.h>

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
    if (class_addMethod(cls, sel, newImp, types)) {
        return origImp;
    }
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
    if (class_addMethod(meta, sel, newImp, types)) {
        return origImp;
    }
    method_setImplementation(method, newImp);
    return origImp;
}

#pragma mark - ═══ Pattern Matching ═══

/*
 * Kiểm tra text có chứa keyword liên quan đến key/license/auth không.
 * Bao gồm cả error messages như "Invalid auth response".
 */
static inline BOOL bp_matchesKeyPattern(NSString *text) {
    if (!text || text.length == 0) return NO;
    NSString *lower = [text lowercaseString];

    static NSArray<NSString*> *patterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        patterns = @[
            /* English — input prompts */
            @"enter key", @"input key", @"license key", @"activation key",
            @"enter code", @"serial number", @"register key", @"verify key",
            @"validate key", @"unlock key", @"redeem code", @"access key",
            @"key expired", @"invalid key", @"wrong key", @"enter password",
            @"activation code", @"product key",
            /* English — auth error messages */
            @"invalid auth", @"auth response", @"auth failed",
            @"authentication failed", @"invalid response",
            @"unauthorized", @"not authorized", @"access denied",
            @"verification failed", @"license expired",
            @"key not found", @"key invalid", @"invalid token",
            @"server denied", @"login failed", @"auth error",
            /* Vietnamese */
            @"nhập key", @"nhập mã", @"kích hoạt", @"xác minh",
            @"đăng ký", @"mã kích hoạt", @"nhập code", @"nhập pass",
            @"vui lòng nhập", @"mật khẩu", @"xác thực thất bại",
            /* Chinese */
            @"输入密钥", @"激活码", @"验证码", @"注册码",
            @"解锁码", @"卡密", @"兑换码", @"授权码",
            @"验证失败", @"授权失败",
            /* DNS / HWID */
            @"install dns", @"install profile", @"dns profile",
            @"device id", @"hwid"
        ];
    });

    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

/*
 * Kiểm tra URL có phải endpoint xác thực key không.
 */
static inline BOOL bp_isVerifyURL(NSString *urlString) {
    if (!urlString || urlString.length == 0) return NO;
    NSString *lower = [urlString lowercaseString];

    static NSArray<NSString*> *safeHosts;
    static dispatch_once_t t1;
    dispatch_once(&t1, ^{
        safeHosts = @[
            @"apple.com", @"icloud.com", @"google.com", @"googleapis.com",
            @"gstatic.com", @"facebook.com", @"fbcdn.net",
            @"unity3d.com", @"unity.com", @"unityads.unity3d.com",
            @"appsflyer.com", @"adjust.com", @"firebase",
            @"crashlytics.com", @"amplitude.com", @"mixpanel.com",
            @"sentry.io", @"bugsnag.com", @"gameanalytics.com"
        ];
    });
    for (NSString *safe in safeHosts) {
        if ([lower containsString:safe]) return NO;
    }

    static NSArray<NSString*> *verifyPatterns;
    static dispatch_once_t t2;
    dispatch_once(&t2, ^{
        verifyPatterns = @[
            @"/verify", @"/check_key", @"/checkkey", @"/check-key",
            @"/auth", @"/license", @"/activate", @"/validate",
            @"/login", @"/register", @"/hwid", @"/device_check",
            @"/serial", @"/key", @"/premium", @"/vip",
            @"/subscribe", @"/unlock", @"/redeem", @"/token",
            @"verify.php", @"check.php", @"auth.php", @"key.php",
            @"license.php", @"activate.php", @"login.php",
            @"api/v1", @"api/v2", @"api/check", @"api/key",
            @"api/auth", @"api/verify", @"api/license"
        ];
    });
    for (NSString *p in verifyPatterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

/*
 * Kiểm tra selector name có phải method xác thực không.
 */
static inline BOOL bp_isVerifySelector(const char *selName) {
    if (!selName) return NO;
    NSString *name = [NSString stringWithUTF8String:selName];
    if (!name) return NO;
    NSString *lower = [name lowercaseString];

    static NSArray<NSString*> *patterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        patterns = @[
            @"verifykey", @"validatekey", @"checklicense", @"checkkey",
            @"isactivated", @"isverified", @"islicensed", @"ispremium",
            @"isvip", @"isunlocked", @"isregistered", @"isauthenticated",
            @"hasvalidkey", @"haslicense", @"keyvalid", @"licensevalid",
            @"keyisvalid", @"iskeycorrect", @"isauthorized", @"iskeyvalid",
            @"checkhwid", @"verifydevice", @"verifyhwid", @"devicecheck",
            @"showkeydialog", @"showlicensedialog", @"showverifydialog",
            @"showauthdialog", @"showkeyinput", @"showkeyalert",
            @"requirekey", @"requirelicense", @"requireactivation",
            @"onkeyverified", @"onlicensechecked", @"onverified",
            @"licenseverified", @"keyverified", @"authsuccess",
            @"checksubscription", @"verifypurchase",
            @"checkauthresponse", @"validateauth", @"authresponse",
            @"handleauthresponse", @"processauthresponse",
            @"onauth", @"authcallback", @"authresult"
        ];
    });

    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

/*
 * Kiểm tra NSUserDefaults key có liên quan đến key/license không.
 */
static inline BOOL bp_isKeyDefaultsKey(NSString *key) {
    if (!key || key.length < 3) return NO;
    NSString *lower = [key lowercaseString];

    if ([lower hasPrefix:@"com.apple."] || [lower hasPrefix:@"apple"] ||
        [lower hasPrefix:@"ns"]         || [lower hasPrefix:@"webkit"] ||
        [lower hasPrefix:@"ck"]         || [lower hasPrefix:@"pk"]     ||
        [lower hasPrefix:@"sdk"]        || [lower hasPrefix:@"firebase"] ||
        [lower hasPrefix:@"google/"]    || [lower hasPrefix:@"fb_"]    ||
        [lower hasPrefix:@"_"]          || [lower hasPrefix:@"gid_"]   ||
        [lower hasPrefix:@"inapp"]      || [lower hasPrefix:@"iap_"]) {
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

#pragma mark - ═══ Auth Response Detection & Patching ═══

/*
 * Kiểm tra NSDictionary có phải auth response không.
 * Yêu cầu: có auth-related key VÀ có failure value.
 * Strict enough để không ảnh hưởng game data.
 */
static inline BOOL bp_isAuthResponse(NSDictionary *dict) {
    if (!dict || dict.count == 0 || dict.count > 50) return NO;

    BOOL hasAuthKey     = NO;
    BOOL hasFailureHint = NO;

    for (NSString *key in dict) {
        NSString *kl = [key lowercaseString];

        /* Strong auth keys */
        if ([kl isEqualToString:@"verified"]  || [kl isEqualToString:@"activated"] ||
            [kl isEqualToString:@"licensed"]  || [kl isEqualToString:@"authorized"] ||
            [kl isEqualToString:@"authenticated"] ||
            [kl containsString:@"auth"]       || [kl containsString:@"license"] ||
            [kl containsString:@"verify"]     || [kl containsString:@"hwid"] ||
            [kl containsString:@"key_valid"]  || [kl containsString:@"keyvalid"] ||
            [kl containsString:@"activate"]) {
            hasAuthKey = YES;
        }

        /* Check for failure values */
        id value = dict[key];
        if ([value isKindOfClass:[NSNumber class]]) {
            /* false/0 on auth-like keys */
            if (![value boolValue] &&
                ([kl containsString:@"valid"]    || [kl containsString:@"success"] ||
                 [kl containsString:@"verified"] || [kl containsString:@"activated"] ||
                 [kl containsString:@"auth"]     || [kl containsString:@"ok"])) {
                hasFailureHint = YES;
            }
            /* true on error keys */
            if ([value boolValue] &&
                ([kl isEqualToString:@"error"] || [kl isEqualToString:@"expired"] ||
                 [kl isEqualToString:@"banned"])) {
                hasFailureHint = YES;
            }
        }
        if ([value isKindOfClass:[NSString class]]) {
            NSString *vl = [(NSString *)value lowercaseString];
            if ([vl containsString:@"invalid"]  || [vl containsString:@"expired"]  ||
                [vl containsString:@"error"]    || [vl containsString:@"failed"]   ||
                [vl containsString:@"denied"]   || [vl containsString:@"unauthorized"] ||
                [vl containsString:@"not found"]|| [vl containsString:@"banned"]) {
                hasFailureHint = YES;
            }
        }
    }

    return (hasAuthKey && hasFailureHint);
}

/*
 * Patch NSDictionary auth response: đổi failure → success.
 * Recursive cho nested dicts.
 */
static inline void bp_patchAuthDict(NSMutableDictionary *dict) {
    for (NSString *key in dict.allKeys) {
        NSString *kl = [key lowercaseString];
        id value = dict[key];

        /* ── Nested dict → recursive ───────────── */
        if ([value isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *nested = [(NSDictionary *)value mutableCopy];
            bp_patchAuthDict(nested);
            dict[key] = nested;
            continue;
        }

        /* ── Boolean success keys → YES ────────── */
        if ([kl isEqualToString:@"success"]    || [kl isEqualToString:@"verified"] ||
            [kl isEqualToString:@"activated"]  || [kl isEqualToString:@"valid"]    ||
            [kl isEqualToString:@"licensed"]   || [kl isEqualToString:@"authorized"] ||
            [kl isEqualToString:@"premium"]    || [kl isEqualToString:@"vip"]      ||
            [kl isEqualToString:@"ok"]         || [kl isEqualToString:@"authenticated"] ||
            [kl containsString:@"is_valid"]    || [kl containsString:@"is_verified"] ||
            [kl containsString:@"is_activated"]|| [kl containsString:@"result"]) {
            if ([value isKindOfClass:[NSNumber class]]) {
                dict[key] = @YES;
            } else if ([value isKindOfClass:[NSString class]]) {
                dict[key] = @"true";
            }
            continue;
        }

        /* ── Boolean error keys → NO ───────────── */
        if ([kl isEqualToString:@"error"]  || [kl isEqualToString:@"expired"] ||
            [kl isEqualToString:@"banned"] || [kl isEqualToString:@"failed"]) {
            if ([value isKindOfClass:[NSNumber class]]) {
                dict[key] = @NO;
            } else if ([value isKindOfClass:[NSString class]]) {
                dict[key] = @"false";
            }
            continue;
        }

        /* ── Status → success ──────────────────── */
        if ([kl isEqualToString:@"status"]) {
            if ([value isKindOfClass:[NSString class]]) {
                dict[key] = @"success";
            } else if ([value isKindOfClass:[NSNumber class]]) {
                dict[key] = @1;
            }
            continue;
        }

        /* ── Code → 200 ───────────────────────── */
        if ([kl isEqualToString:@"code"] || [kl isEqualToString:@"statuscode"]) {
            dict[key] = @200;
            continue;
        }

        /* ── Message → OK ──────────────────────── */
        if ([kl isEqualToString:@"message"] || [kl isEqualToString:@"msg"] ||
            [kl isEqualToString:@"reason"]) {
            if ([value isKindOfClass:[NSString class]]) {
                NSString *vl = [(NSString *)value lowercaseString];
                if ([vl containsString:@"invalid"] || [vl containsString:@"error"] ||
                    [vl containsString:@"failed"]  || [vl containsString:@"denied"] ||
                    [vl containsString:@"expired"]) {
                    dict[key] = @"OK";
                }
            }
            continue;
        }

        /* ── Expire → far future ───────────────── */
        if ([kl containsString:@"expire"] || [kl containsString:@"expiry"]) {
            if ([value isKindOfClass:[NSString class]]) {
                dict[key] = @"2099-12-31T23:59:59Z";
            } else if ([value isKindOfClass:[NSNumber class]]) {
                dict[key] = @4102444799;
            }
            continue;
        }

        /* ── String values containing error text → fix ── */
        if ([value isKindOfClass:[NSString class]]) {
            NSString *vl = [(NSString *)value lowercaseString];
            if ([vl containsString:@"invalid"] || [vl containsString:@"expired"] ||
                [vl containsString:@"unauthorized"] || [vl containsString:@"denied"] ||
                [vl containsString:@"banned"]) {
                dict[key] = @"valid";
            }
        }
    }
}

#pragma mark - ═══ Namespace ═══

namespace KeyBypass {
    bool initialize(void);

    void hookUIClasses(void);
    void hookResponseParsing(void);   /* JSON + NSURLSession hooks */
    void hookUserDefaults(void);
    void startUIScanner(void);
    void scanAndPatchRuntime(void);
}

#endif /* BYPASS_H */
