/*
 * bypass.h — KeyBypass v2.2 (Menu Activation)
 * ═══════════════════════════════════════════════════
 * v2.2:
 *   - Thêm bp_isMenuClassName() — nhận diện class mod menu
 *   - Thêm hookWindowAddSubview() — bắt key views khi add vào window
 *   - Thêm activateHiddenMenus() — tìm và force-show menu ẩn
 *   - Thêm startEarlyScanner() — scan UI ngay 1s sau constructor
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

#pragma mark - ═══ Pattern Matching ═══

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
            @"vui lòng nhập", @"mật khẩu", @"xác thực thất bại",
            @"输入密钥", @"激活码", @"验证码", @"注册码",
            @"解锁码", @"卡密", @"兑换码", @"授权码",
            @"验证失败", @"授权失败",
            @"install dns", @"install profile", @"dns profile",
            @"device id", @"hwid"
        ];
    });
    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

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

static inline BOOL bp_isVerifySelector(const char *selName) {
    if (!selName) return NO;
    NSString *lower = [[NSString stringWithUTF8String:selName] lowercaseString];
    if (!lower) return NO;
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

static inline BOOL bp_isKeyDefaultsKey(NSString *key) {
    if (!key || key.length < 3) return NO;
    NSString *lower = [key lowercaseString];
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

#pragma mark - ═══ Auth Response Patching ═══

static inline BOOL bp_isAuthResponse(NSDictionary *dict) {
    if (!dict || dict.count == 0 || dict.count > 50) return NO;
    BOOL hasAuthKey = NO, hasFailureHint = NO;
    for (NSString *key in dict) {
        NSString *kl = [key lowercaseString];
        if ([kl isEqualToString:@"verified"]  || [kl isEqualToString:@"activated"] ||
            [kl isEqualToString:@"licensed"]  || [kl isEqualToString:@"authorized"] ||
            [kl containsString:@"auth"]  || [kl containsString:@"license"] ||
            [kl containsString:@"verify"]|| [kl containsString:@"hwid"] ||
            [kl containsString:@"key_valid"] || [kl containsString:@"activate"]) {
            hasAuthKey = YES;
        }
        id value = dict[key];
        if ([value isKindOfClass:[NSNumber class]]) {
            if (![value boolValue] &&
                ([kl containsString:@"valid"] || [kl containsString:@"success"] ||
                 [kl containsString:@"verified"] || [kl containsString:@"auth"])) {
                hasFailureHint = YES;
            }
            if ([value boolValue] &&
                ([kl isEqualToString:@"error"] || [kl isEqualToString:@"expired"] ||
                 [kl isEqualToString:@"banned"])) {
                hasFailureHint = YES;
            }
        }
        if ([value isKindOfClass:[NSString class]]) {
            NSString *vl = [(NSString *)value lowercaseString];
            if ([vl containsString:@"invalid"] || [vl containsString:@"expired"] ||
                [vl containsString:@"error"]   || [vl containsString:@"failed"] ||
                [vl containsString:@"denied"]  || [vl containsString:@"unauthorized"]) {
                hasFailureHint = YES;
            }
        }
    }
    return (hasAuthKey && hasFailureHint);
}

static inline void bp_patchAuthDict(NSMutableDictionary *dict) {
    for (NSString *key in dict.allKeys) {
        NSString *kl = [key lowercaseString];
        id value = dict[key];
        if ([value isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *nested = [(NSDictionary *)value mutableCopy];
            bp_patchAuthDict(nested);
            dict[key] = nested;
            continue;
        }
        if ([kl isEqualToString:@"success"]   || [kl isEqualToString:@"verified"] ||
            [kl isEqualToString:@"activated"]  || [kl isEqualToString:@"valid"]    ||
            [kl isEqualToString:@"licensed"]   || [kl isEqualToString:@"authorized"] ||
            [kl isEqualToString:@"premium"]    || [kl isEqualToString:@"vip"]      ||
            [kl isEqualToString:@"ok"]         || [kl containsString:@"result"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"true" : @YES;
            continue;
        }
        if ([kl isEqualToString:@"error"] || [kl isEqualToString:@"expired"] ||
            [kl isEqualToString:@"banned"]|| [kl isEqualToString:@"failed"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"false" : @NO;
            continue;
        }
        if ([kl isEqualToString:@"status"]) {
            dict[key] = [value isKindOfClass:[NSString class]] ? @"success" : @1;
            continue;
        }
        if ([kl isEqualToString:@"code"] || [kl isEqualToString:@"statuscode"]) {
            dict[key] = @200; continue;
        }
        if ([kl isEqualToString:@"message"] || [kl isEqualToString:@"msg"]) {
            if ([value isKindOfClass:[NSString class]]) {
                NSString *vl = [(NSString *)value lowercaseString];
                if ([vl containsString:@"invalid"] || [vl containsString:@"error"] ||
                    [vl containsString:@"failed"]  || [vl containsString:@"denied"]) {
                    dict[key] = @"OK";
                }
            }
            continue;
        }
        if ([kl containsString:@"expire"]) {
            dict[key] = [value isKindOfClass:[NSString class]]
                ? @"2099-12-31T23:59:59Z" : @4102444799;
            continue;
        }
        if ([value isKindOfClass:[NSString class]]) {
            NSString *vl = [(NSString *)value lowercaseString];
            if ([vl containsString:@"invalid"] || [vl containsString:@"unauthorized"] ||
                [vl containsString:@"banned"]) {
                dict[key] = @"valid";
            }
        }
    }
}

#pragma mark - ═══ Menu Class Detection ═══

/*
 * Kiểm tra class name có phải mod menu class không.
 * Dùng để tìm class → lấy singleton → set auth properties → show menu.
 */
static inline BOOL bp_isMenuClassName(const char *name) {
    if (!name) return NO;
    NSString *lower = [[NSString stringWithUTF8String:name] lowercaseString];
    if (!lower) return NO;
    if ([lower hasPrefix:@"ui"] || [lower hasPrefix:@"ns"] || [lower hasPrefix:@"ca"] ||
        [lower hasPrefix:@"_"]  || [lower hasPrefix:@"cf"] || [lower hasPrefix:@"wk"] ||
        [lower hasPrefix:@"av"] || [lower hasPrefix:@"sk"] || [lower hasPrefix:@"gk"] ||
        [lower hasPrefix:@"mk"] || [lower hasPrefix:@"pk"] || [lower hasPrefix:@"ck"] ||
        [lower hasPrefix:@"os_"]|| [lower hasPrefix:@"mt"]) {
        return NO;
    }
    return ([lower containsString:@"modmenu"]   || [lower containsString:@"mod_menu"]   ||
            [lower containsString:@"cheatmenu"] || [lower containsString:@"cheat_menu"] ||
            [lower containsString:@"hackmenu"]  || [lower containsString:@"hack_menu"]  ||
            [lower containsString:@"floatmenu"] || [lower containsString:@"floating"]   ||
            [lower containsString:@"menuview"]  || [lower containsString:@"menucontrol"]||
            [lower containsString:@"menumanag"] || [lower containsString:@"menuhelper"] ||
            [lower containsString:@"imgui"]     || [lower containsString:@"menuoverlay"]||
            [lower containsString:@"menupatch"] || [lower containsString:@"menubutton"] ||
            [lower containsString:@"menumain"]  || [lower containsString:@"menubase"]   ||
            [lower containsString:@"menuloader"]|| [lower containsString:@"menusetup"]  ||
            [lower containsString:@"iospatch"]  || [lower containsString:@"iosmenu"]    ||
            [lower containsString:@"patchmenu"] || [lower containsString:@"gamemenu"]   ||
            [lower containsString:@"menuhack"]  || [lower containsString:@"toolmenu"]);
}

/*
 * Kiểm tra class có vẻ liên quan đến mod/hack không (broader check).
 * Dùng cho view unhiding — an toàn hơn vì chỉ unhide, không gọi methods.
 */
static inline BOOL bp_isNonSystemClass(const char *name) {
    if (!name || name[0] == '_') return NO;
    if (strncmp(name, "NS", 2) == 0 || strncmp(name, "UI", 2) == 0 ||
        strncmp(name, "CA", 2) == 0 || strncmp(name, "CF", 2) == 0 ||
        strncmp(name, "CG", 2) == 0 || strncmp(name, "CI", 2) == 0 ||
        strncmp(name, "AV", 2) == 0 || strncmp(name, "SK", 2) == 0 ||
        strncmp(name, "MK", 2) == 0 || strncmp(name, "CL", 2) == 0 ||
        strncmp(name, "WK", 2) == 0 || strncmp(name, "GK", 2) == 0 ||
        strncmp(name, "SC", 2) == 0 || strncmp(name, "PK", 2) == 0 ||
        strncmp(name, "MT", 2) == 0 || strncmp(name, "OS_",3) == 0 ||
        strncmp(name, "GC", 2) == 0 || strncmp(name, "AF", 2) == 0 ||
        strncmp(name, "BP", 2) == 0 || strstr(name, "KeyBypass")) {
        return NO;
    }
    return YES;
}

#pragma mark - ═══ Namespace ═══

namespace KeyBypass {
    bool initialize(void);

    void hookUIClasses(void);
    void hookResponseParsing(void);
    void hookUserDefaults(void);
    void hookWindowAddSubview(void);   /* NEW v2.2 */
    void startUIScanner(void);
    void startEarlyScanner(void);      /* NEW v2.2 */
    void scanAndPatchRuntime(void);
    void activateHiddenMenus(void);    /* NEW v2.2 */
}

#endif /* BYPASS_H */
