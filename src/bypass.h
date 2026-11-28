/*
 * bypass.h — KeyBypass Universal Mod Menu Bypass
 * ═══════════════════════════════════════════════════
 * Header chung: logging, swizzle utility, pattern matching,
 * và khai báo namespace KeyBypass.
 *
 * Dylib này vượt qua cơ chế bắt nhập key/license
 * của các mod menu đã được tiêm vào IPA.
 *
 * Hỗ trợ bypass:
 *   • Key input dialog (UIAlertController / custom VC)
 *   • Full-screen blocking overlay
 *   • Server-side key verification (NSURLProtocol)
 *   • NSUserDefaults stored key status
 *   • ObjC runtime verification methods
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

/*
 * Swizzle instance method trên class.
 * Trả về IMP gốc (original implementation) để gọi lại.
 * An toàn kể cả khi method được kế thừa từ superclass.
 */
static inline IMP bp_swizzle_instance(Class cls, SEL sel, IMP newImp) {
    if (!cls || !sel || !newImp) return NULL;

    Method method = class_getInstanceMethod(cls, sel);
    if (!method) return NULL;

    IMP origImp = method_getImplementation(method);
    const char *types = method_getTypeEncoding(method);

    /* Nếu method kế thừa → thêm bản mới cho class này */
    if (class_addMethod(cls, sel, newImp, types)) {
        return origImp;            /* origImp = super's impl */
    }
    /* Method thuộc class này → thay trực tiếp */
    method_setImplementation(method, newImp);
    return origImp;
}

/*
 * Swizzle class method (hoạt động trên metaclass).
 */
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
 * Kiểm tra text có chứa keyword liên quan đến key/license không.
 * Hỗ trợ: English, Vietnamese, Chinese.
 */
static inline BOOL bp_matchesKeyPattern(NSString *text) {
    if (!text || text.length == 0) return NO;

    NSString *lower = [text lowercaseString];

    static NSArray<NSString*> *patterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        patterns = @[
            /* English */
            @"enter key", @"input key", @"license key", @"activation key",
            @"enter code", @"serial number", @"register key", @"verify key",
            @"validate key", @"unlock key", @"redeem code", @"access key",
            @"key expired", @"invalid key", @"wrong key", @"enter password",
            @"activation code", @"product key",
            /* Single keywords (cần > 1 indicator) */
            @"nhập key", @"nhập mã", @"kích hoạt", @"xác minh",
            @"đăng ký", @"mã kích hoạt", @"nhập code", @"nhập pass",
            @"vui lòng nhập", @"mật khẩu",
            /* Chinese */
            @"输入密钥", @"激活码", @"验证码", @"注册码",
            @"解锁码", @"卡密", @"兑换码", @"授权码",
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

    /* Bỏ qua các host hệ thống */
    static NSArray<NSString*> *safeHosts;
    static dispatch_once_t t1;
    dispatch_once(&t1, ^{
        safeHosts = @[
            @"apple.com", @"icloud.com", @"google.com", @"googleapis.com",
            @"gstatic.com", @"facebook.com", @"fbcdn.net",
            @"unity3d.com", @"unity.com",
            @"appsflyer.com", @"adjust.com", @"firebase",
            @"crashlytics.com", @"amplitude.com", @"mixpanel.com",
            @"sentry.io", @"bugsnag.com"
        ];
    });
    for (NSString *safe in safeHosts) {
        if ([lower containsString:safe]) return NO;
    }

    /* Patterns xác thực */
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
            @"showauthdialog", @"showkeyprompt", @"showkeyinput",
            @"requirekey", @"requirelicense", @"requireactivation",
            @"onkeyverified", @"onlicensechecked", @"onverified",
            @"licenseverified", @"keyverified", @"authsuccess",
            @"checksubscription", @"verifypurchase"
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

    /* Bỏ qua system keys */
    if ([lower hasPrefix:@"com.apple."] || [lower hasPrefix:@"apple"] ||
        [lower hasPrefix:@"ns"]         || [lower hasPrefix:@"webkit"] ||
        [lower hasPrefix:@"ck"]         || [lower hasPrefix:@"pk"]     ||
        [lower hasPrefix:@"sdk"]        || [lower hasPrefix:@"firebase"] ||
        [lower hasPrefix:@"google/"]    || [lower hasPrefix:@"fb_"]    ||
        [lower hasPrefix:@"_"]          || [lower hasPrefix:@"gid_"]   ||
        [lower hasPrefix:@"inapp"]      || [lower hasPrefix:@"iap_"]) {
        return NO;
    }

    /* Exact matches */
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

    /* Substring matches */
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

#pragma mark - ═══ Namespace ═══

namespace KeyBypass {
    bool initialize(void);

    void hookUIClasses(void);
    void hookNetworkClasses(void);
    void hookUserDefaults(void);
    void startUIScanner(void);
    void scanAndPatchRuntime(void);
}

#endif /* BYPASS_H */
