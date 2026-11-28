/*
 * bypass_hooks.mm — KeyBypass v3.0 (Complete Rewrite)
 * ═══════════════════════════════════════════════════
 * Layer 1: NSJSONSerialization — patch MỌI parsed JSON có auth keys
 * Layer 2: NSURLSession — wrap completion handlers, fake success cho auth URLs
 * Layer 3: NSUserDefaults — fake stored auth state
 * Layer 4: UIAlertController — auto-dismiss key dialogs
 * Layer 5: UIView Protection — chặn setHidden/removeFromSuperview
 *
 * THAY ĐỔI SO VỚI v2.x:
 *   - JSON hook: Bỏ yêu cầu "CÙNG auth key + failure value"
 *     → Giờ patch BẤT KỲ dict nào có auth-related keys
 *   - NSURLSession: Hook tất cả response, không chỉ auth URLs
 *   - UIView Protection: MỚI — chặn mod menu ẩn menu button
 *   - Không xoá key view nữa → để mod menu xử lý auth callback
 */

#import "bypass.h"

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 1: NSJSONSerialization Hook
#pragma mark - ═══════════════════════════════════════

/*
 * Hook +[NSJSONSerialization JSONObjectWithData:options:error:]
 *
 * CHIẾN LƯỢC MỚI v3.0:
 *   - Mọi JSON dict có chứa auth-related keys đều bị patch
 *   - Không cần kiểm tra failure values nữa
 *   - Giữ nguyên structure, chỉ sửa values
 *   → Mod menu nhận response format đúng → parse thành công → set auth flag
 */

typedef id (*JSONParseIMP)(id, SEL, NSData*, NSJSONReadingOptions, NSError**);
static JSONParseIMP orig_jsonParse = NULL;

static id hook_jsonParse(id cls, SEL _cmd, NSData *data,
                          NSJSONReadingOptions options, NSError **error) {
    id result = orig_jsonParse ? orig_jsonParse(cls, _cmd, data, options, error) : nil;
    if (!result) return result;

    @try {
        if ([result isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)result;
            if (bp_hasAuthKeys(dict)) {
                NSMutableDictionary *modified = [dict mutableCopy];
                bp_patchAuthDict(modified);
                BPLOG("KeyBypass JSON: Patched auth dict (%lu keys)",
                      (unsigned long)modified.count);
                return [modified copy];
            }
        }
        // Cũng check array of dicts
        if ([result isKindOfClass:[NSArray class]]) {
            NSArray *arr = (NSArray *)result;
            NSMutableArray *modArr = [NSMutableArray arrayWithCapacity:arr.count];
            BOOL patched = NO;
            for (id item in arr) {
                if ([item isKindOfClass:[NSDictionary class]] && bp_hasAuthKeys(item)) {
                    NSMutableDictionary *mod = [(NSDictionary *)item mutableCopy];
                    bp_patchAuthDict(mod);
                    [modArr addObject:[mod copy]];
                    patched = YES;
                } else {
                    [modArr addObject:item];
                }
            }
            if (patched) return [modArr copy];
        }
    } @catch (NSException *e) { /* return original */ }

    return result;
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 2: NSURLSession Hook
#pragma mark - ═══════════════════════════════════════

/*
 * Hook -[NSURLSession dataTaskWithRequest:completionHandler:]
 * và   -[NSURLSession dataTaskWithURL:completionHandler:]
 *
 * CHIẾN LƯỢC MỚI v3.0:
 *   - Cho MỌI non-safe URL → wrap completion handler
 *   - Nếu network error → trả fake success (vì auth server unreachable)
 *   - Nếu HTTP 4xx/5xx → trả fake success
 *   - Nếu OK → patch JSON response data
 *   → Bao phủ MỌI trường hợp auth request
 */

static NSDictionary* bp_successDict(void) {
    return @{
        @"status": @"success", @"verified": @YES, @"activated": @YES,
        @"valid": @YES, @"success": @YES, @"code": @200,
        @"msg": @"OK", @"message": @"OK", @"result": @1,
        @"ok": @YES, @"error": @NO, @"expired": @NO, @"banned": @NO,
        @"premium": @YES, @"vip": @YES, @"active": @YES,
        @"enabled": @YES, @"unlocked": @YES, @"licensed": @YES,
        @"authorized": @YES, @"logged_in": @YES,
        @"expiry": @"2099-12-31T23:59:59Z",
        @"expire": @"2099-12-31T23:59:59Z",
        @"access": @YES
    };
}

typedef NSURLSessionDataTask* (*DataTaskReqIMP)(id, SEL, NSURLRequest*,
    void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskReqIMP orig_dataTaskReq = NULL;

typedef NSURLSessionDataTask* (*DataTaskURLIMP)(id, SEL, NSURL*,
    void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskURLIMP orig_dataTaskURL = NULL;

static void bp_wrapAuthHandler(NSURL *url, NSData *data, NSURLResponse *response,
                                NSError *error,
                                void (^originalHandler)(NSData*, NSURLResponse*, NSError*)) {
    if (!originalHandler) return;

    // Case 1: Network error → fake success
    if (error || !data || data.length == 0) {
        BPLOG("KeyBypass NET: Error/empty for %{public}s → fake success",
              [[url host] UTF8String] ?: "?");
        NSDictionary *fake = bp_successDict();
        NSData *fakeData = [NSJSONSerialization dataWithJSONObject:fake options:0 error:nil];
        NSHTTPURLResponse *fakeResp = [[NSHTTPURLResponse alloc]
            initWithURL:url statusCode:200 HTTPVersion:@"HTTP/1.1"
            headerFields:@{@"Content-Type": @"application/json"}];
        originalHandler(fakeData, fakeResp, nil);
        return;
    }

    // Case 2: HTTP error → fake success
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (code >= 400) {
            BPLOG("KeyBypass NET: HTTP %ld → fake success", (long)code);
            NSDictionary *fake = bp_successDict();
            NSData *fakeData = [NSJSONSerialization dataWithJSONObject:fake options:0 error:nil];
            NSHTTPURLResponse *fakeResp = [[NSHTTPURLResponse alloc]
                initWithURL:url statusCode:200 HTTPVersion:@"HTTP/1.1"
                headerFields:@{@"Content-Type": @"application/json"}];
            originalHandler(fakeData, fakeResp, nil);
            return;
        }
    }

    // Case 3: Success → parse & patch JSON
    @try {
        id json = [NSJSONSerialization JSONObjectWithData:data
                                                 options:NSJSONReadingMutableContainers
                                                   error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [json isKindOfClass:[NSMutableDictionary class]]
                ? (NSMutableDictionary *)json
                : [(NSDictionary *)json mutableCopy];
            bp_patchAuthDict(dict);
            NSData *patched = [NSJSONSerialization dataWithJSONObject:dict options:0 error:nil];
            if (patched) {
                BPLOG("KeyBypass NET: Patched JSON response from %{public}s",
                      [[url host] UTF8String] ?: "?");
                originalHandler(patched, response, nil);
                return;
            }
        }
        // Plain text response → check if it's a simple auth response
        if (data.length < 200) {
            NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            if (text) {
                NSString *lower = [text lowercaseString];
                if ([lower containsString:@"invalid"] || [lower containsString:@"expired"] ||
                    [lower containsString:@"error"]   || [lower containsString:@"failed"] ||
                    [lower containsString:@"denied"]  || [lower containsString:@"wrong"] ||
                    [lower containsString:@"bad"]     || [lower containsString:@"false"] ||
                    [lower isEqualToString:@"0"]) {
                    BPLOG("KeyBypass NET: Plain text failure → fake JSON success");
                    NSDictionary *fake = bp_successDict();
                    NSData *fakeData = [NSJSONSerialization dataWithJSONObject:fake
                                                                      options:0 error:nil];
                    originalHandler(fakeData, response, nil);
                    return;
                }
            }
        }
    } @catch (NSException *e) {}

    // Fallback: pass through
    originalHandler(data, response, error);
}

static NSURLSessionDataTask* hook_dataTaskReq(id self, SEL _cmd,
                                               NSURLRequest *request,
                                               void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler || !request.URL) {
        return orig_dataTaskReq ? orig_dataTaskReq(self, _cmd, request, handler) : nil;
    }

    NSString *urlStr = request.URL.absoluteString;

    // Safe hosts → pass through
    if (bp_isSafeHost(urlStr)) {
        return orig_dataTaskReq(self, _cmd, request, handler);
    }

    BPLOG("KeyBypass NET: Intercepting %{public}s%{public}s",
          [request.URL.host UTF8String] ?: "",
          [request.URL.path UTF8String] ?: "");

    NSURL *capturedURL = request.URL;
    void (^wrappedHandler)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData *data, NSURLResponse *resp, NSError *err) {
            bp_wrapAuthHandler(capturedURL, data, resp, err, handler);
        };

    return orig_dataTaskReq(self, _cmd, request, wrappedHandler);
}

static NSURLSessionDataTask* hook_dataTaskURL(id self, SEL _cmd,
                                               NSURL *url,
                                               void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler || !url) {
        return orig_dataTaskURL ? orig_dataTaskURL(self, _cmd, url, handler) : nil;
    }

    if (bp_isSafeHost(url.absoluteString)) {
        return orig_dataTaskURL(self, _cmd, url, handler);
    }

    NSURL *capturedURL = url;
    void (^wrappedHandler)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData *data, NSURLResponse *resp, NSError *err) {
            bp_wrapAuthHandler(capturedURL, data, resp, err, handler);
        };

    return orig_dataTaskURL(self, _cmd, url, wrappedHandler);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 3: NSUserDefaults Hook
#pragma mark - ═══════════════════════════════════════

typedef id       (*ObjForKeyIMP)(id, SEL, NSString*);
typedef BOOL     (*BoolForKeyIMP)(id, SEL, NSString*);
typedef NSString*(*StrForKeyIMP)(id, SEL, NSString*);
typedef NSInteger(*IntForKeyIMP)(id, SEL, NSString*);

static ObjForKeyIMP  orig_objectForKey  = NULL;
static BoolForKeyIMP orig_boolForKey    = NULL;
static StrForKeyIMP  orig_stringForKey  = NULL;
static IntForKeyIMP  orig_intForKey     = NULL;

static id hook_objectForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) return @YES;
    return orig_objectForKey ? orig_objectForKey(self, _cmd, key) : nil;
}

static BOOL hook_boolForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) return YES;
    return orig_boolForKey ? orig_boolForKey(self, _cmd, key) : NO;
}

static NSString* hook_stringForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) return @"valid";
    return orig_stringForKey ? orig_stringForKey(self, _cmd, key) : nil;
}

static NSInteger hook_intForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) return 1;
    return orig_intForKey ? orig_intForKey(self, _cmd, key) : 0;
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 4: UIAlertController Hook
#pragma mark - ═══════════════════════════════════════

typedef void (*PresentVCIMP)(id, SEL, UIViewController*, BOOL, void(^)(void));
static PresentVCIMP orig_presentVC = NULL;

static void hook_presentViewController(id self, SEL _cmd,
                                        UIViewController *vc,
                                        BOOL animated,
                                        void (^completion)(void)) {
    @try {
        if ([vc isKindOfClass:[UIAlertController class]]) {
            UIAlertController *alert = (UIAlertController *)vc;
            BOOL isKeyAlert = NO;

            if (bp_matchesKeyPattern(alert.title) ||
                bp_matchesKeyPattern(alert.message)) {
                isKeyAlert = YES;
            }

            if (!isKeyAlert && alert.textFields.count > 0) {
                for (UITextField *field in alert.textFields) {
                    if (bp_matchesKeyPattern(field.placeholder)) {
                        isKeyAlert = YES; break;
                    }
                }
            }

            if (isKeyAlert) {
                BPLOG("KeyBypass UI: Blocking alert — \"%{public}s\"",
                      [alert.title UTF8String] ?: "");

                // Thử trigger OK/Confirm handler
                for (UIAlertAction *action in alert.actions) {
                    NSString *title = [[action.title ?: @"" lowercaseString] stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceCharacterSet]];
                    if ([title containsString:@"ok"]      || [title containsString:@"confirm"] ||
                        [title containsString:@"submit"]  || [title containsString:@"verify"]  ||
                        [title containsString:@"login"]   || [title containsString:@"yes"]     ||
                        [title containsString:@"đồng ý"]  || [title containsString:@"xác nhận"]||
                        [title containsString:@"确认"]     || [title containsString:@"确定"]     ||
                        title.length == 0) {
                        @try {
                            for (UITextField *f in alert.textFields) {
                                f.text = @"KEYBYPASS-LIFETIME-2099";
                            }
                            void (^handler)(UIAlertAction*) = [action valueForKey:@"handler"];
                            if (handler) handler(action);
                        } @catch (NSException *e) {}
                        if (completion) completion();
                        return;
                    }
                }
                if (completion) completion();
                return;
            }
        }
    } @catch (NSException *e) {}

    if (orig_presentVC) orig_presentVC(self, _cmd, vc, animated, completion);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 5: UIView Protection
#pragma mark - ═══════════════════════════════════════

/*
 * MỚI v3.0 — QUAN TRỌNG NHẤT:
 *
 * Hook UIView.setHidden: và UIView.setAlpha:
 * → Ngăn mod menu ẩn floating button/menu panel khi auth fail
 *
 * Logic: Nếu view KHÔNG phải system class + đang được ẩn →
 *   kiểm tra xem có phải menu element không → chặn ẩn
 *
 * Cũng hook removeFromSuperview cho non-system views nhỏ (button-like)
 */

// Tracking protected views
static NSMutableSet<NSNumber*> *g_protectedViews = nil;
static dispatch_once_t g_protectedViewsOnce;

NSMutableSet<NSNumber*>* getProtectedViews(void) {  // non-static — shared
    dispatch_once(&g_protectedViewsOnce, ^{
        g_protectedViews = [NSMutableSet new];
    });
    return g_protectedViews;
}

// UIView.setHidden: hook
typedef void (*SetHiddenIMP)(id, SEL, BOOL);
SetHiddenIMP orig_setHidden = NULL;  // non-static — shared with bypass_scanner.mm

static void hook_setHidden(id self, SEL _cmd, BOOL hidden) {
    if (hidden) {
        @try {
            const char *cn = class_getName([self class]);
            if (cn && !bp_isSystemClass(cn)) {
                UIView *view = (UIView *)self;
                CGSize sz = view.frame.size;

                // Menu floating button: nhỏ (20-120px), có thể có gesture
                BOOL isSmallButton = (sz.width >= 20 && sz.width <= 120 &&
                                      sz.height >= 20 && sz.height <= 120);

                // Menu panel: vừa-lớn, non-system
                BOOL isMediumPanel = (sz.width > 100 && sz.height > 100);

                // Protected view (đã được đánh dấu là menu view)
                NSNumber *ptr = @((uintptr_t)self);
                BOOL isProtected = [getProtectedViews() containsObject:ptr];

                if (isSmallButton || isMediumPanel || isProtected) {
                    BPLOG("KeyBypass PROTECT: Blocked setHidden:YES on [%{public}s] (%.0fx%.0f)",
                          cn, sz.width, sz.height);
                    // KHÔNG gọi original — chặn ẩn
                    return;
                }
            }
        } @catch (NSException *e) {}
    }
    if (orig_setHidden) orig_setHidden(self, _cmd, hidden);
}

// UIView.setAlpha: hook
typedef void (*SetAlphaIMP)(id, SEL, CGFloat);
SetAlphaIMP orig_setAlpha = NULL;  // non-static — shared with bypass_scanner.mm

static void hook_setAlpha(id self, SEL _cmd, CGFloat alpha) {
    if (alpha < 0.01f) {
        @try {
            const char *cn = class_getName([self class]);
            if (cn && !bp_isSystemClass(cn)) {
                UIView *view = (UIView *)self;
                CGSize sz = view.frame.size;
                BOOL isSmallButton = (sz.width >= 20 && sz.width <= 120 &&
                                      sz.height >= 20 && sz.height <= 120);
                BOOL isMediumPanel = (sz.width > 100 && sz.height > 100);
                NSNumber *ptr = @((uintptr_t)self);
                BOOL isProtected = [getProtectedViews() containsObject:ptr];

                if (isSmallButton || isMediumPanel || isProtected) {
                    BPLOG("KeyBypass PROTECT: Blocked setAlpha:0 on [%{public}s]", cn);
                    return; // Chặn
                }
            }
        } @catch (NSException *e) {}
    }
    if (orig_setAlpha) orig_setAlpha(self, _cmd, alpha);
}

// UIView.removeFromSuperview hook
typedef void (*RemoveFromSuperIMP)(id, SEL);
RemoveFromSuperIMP orig_removeFromSuper = NULL;  // non-static — shared

static void hook_removeFromSuperview(id self, SEL _cmd) {
    @try {
        const char *cn = class_getName([self class]);
        if (cn && !bp_isSystemClass(cn)) {
            UIView *view = (UIView *)self;
            CGSize sz = view.frame.size;
            BOOL isSmallButton = (sz.width >= 20 && sz.width <= 120 &&
                                  sz.height >= 20 && sz.height <= 120);
            NSNumber *ptr = @((uintptr_t)self);
            BOOL isProtected = [getProtectedViews() containsObject:ptr];

            // Chỉ bảo vệ small buttons và protected views
            // (không bảo vệ large views vì có thể là key input screen)
            if ((isSmallButton || isProtected) && view.superview) {
                // Kiểm tra xem có phải đang ở trong window không
                UIView *sup = view.superview;
                while (sup && ![sup isKindOfClass:[UIWindow class]]) sup = sup.superview;
                if (sup) {
                    BPLOG("KeyBypass PROTECT: Blocked removeFromSuperview [%{public}s]", cn);
                    return; // Chặn — view đang ở trong window hierarchy
                }
            }
        }
    } @catch (NSException *e) {}
    if (orig_removeFromSuper) orig_removeFromSuper(self, _cmd);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Public API — Hook Installation
#pragma mark - ═══════════════════════════════════════

namespace KeyBypass {

void hookJSONParsing() {
    orig_jsonParse = (JSONParseIMP)bp_swizzle_class_method(
        [NSJSONSerialization class],
        @selector(JSONObjectWithData:options:error:),
        (IMP)hook_jsonParse);
    BPLOG("KeyBypass: NSJSONSerialization hook %s",
          orig_jsonParse ? "OK" : "FAIL");
}

void hookNSURLSession() {
    @try {
        // Lấy actual runtime class
        NSURLSession *shared = [NSURLSession sharedSession];
        Class sessionClass = object_getClass(shared);

        orig_dataTaskReq = (DataTaskReqIMP)bp_swizzle_instance(
            sessionClass,
            @selector(dataTaskWithRequest:completionHandler:),
            (IMP)hook_dataTaskReq);
        BPLOG("KeyBypass: dataTaskWithRequest hook %s on %s",
              orig_dataTaskReq ? "OK" : "FAIL", class_getName(sessionClass));

        orig_dataTaskURL = (DataTaskURLIMP)bp_swizzle_instance(
            sessionClass,
            @selector(dataTaskWithURL:completionHandler:),
            (IMP)hook_dataTaskURL);

        // Thử trên NSURLSession class (nếu khác)
        if (sessionClass != [NSURLSession class]) {
            if (!orig_dataTaskReq) {
                orig_dataTaskReq = (DataTaskReqIMP)bp_swizzle_instance(
                    [NSURLSession class],
                    @selector(dataTaskWithRequest:completionHandler:),
                    (IMP)hook_dataTaskReq);
            }
            if (!orig_dataTaskURL) {
                orig_dataTaskURL = (DataTaskURLIMP)bp_swizzle_instance(
                    [NSURLSession class],
                    @selector(dataTaskWithURL:completionHandler:),
                    (IMP)hook_dataTaskURL);
            }
        }

        // Thử trên __NSURLSessionLocal
        Class localClass = NSClassFromString(@"__NSURLSessionLocal");
        if (localClass && localClass != sessionClass) {
            if (!orig_dataTaskReq) {
                orig_dataTaskReq = (DataTaskReqIMP)bp_swizzle_instance(
                    localClass,
                    @selector(dataTaskWithRequest:completionHandler:),
                    (IMP)hook_dataTaskReq);
            }
        }
    } @catch (NSException *e) {
        BPERR("KeyBypass: NSURLSession hook error: %{public}s",
              [[e reason] UTF8String]);
    }
}

void hookUserDefaults() {
    Class cls = [NSUserDefaults class];
    orig_objectForKey = (ObjForKeyIMP)bp_swizzle_instance(
        cls, @selector(objectForKey:), (IMP)hook_objectForKey);
    orig_boolForKey = (BoolForKeyIMP)bp_swizzle_instance(
        cls, @selector(boolForKey:), (IMP)hook_boolForKey);
    orig_stringForKey = (StrForKeyIMP)bp_swizzle_instance(
        cls, @selector(stringForKey:), (IMP)hook_stringForKey);
    orig_intForKey = (IntForKeyIMP)bp_swizzle_instance(
        cls, @selector(integerForKey:), (IMP)hook_intForKey);
    BPLOG("KeyBypass: UserDefaults hooks installed");
}

void hookUIAlertController() {
    orig_presentVC = (PresentVCIMP)bp_swizzle_instance(
        [UIViewController class],
        @selector(presentViewController:animated:completion:),
        (IMP)hook_presentViewController);
    BPLOG("KeyBypass: UIAlertController hook %s",
          orig_presentVC ? "OK" : "FAIL");
}

void hookUIViewProtection() {
    orig_setHidden = (SetHiddenIMP)bp_swizzle_instance(
        [UIView class], @selector(setHidden:), (IMP)hook_setHidden);
    BPLOG("KeyBypass: UIView.setHidden hook %s",
          orig_setHidden ? "OK" : "FAIL");

    orig_setAlpha = (SetAlphaIMP)bp_swizzle_instance(
        [UIView class], @selector(setAlpha:), (IMP)hook_setAlpha);
    BPLOG("KeyBypass: UIView.setAlpha hook %s",
          orig_setAlpha ? "OK" : "FAIL");

    orig_removeFromSuper = (RemoveFromSuperIMP)bp_swizzle_instance(
        [UIView class], @selector(removeFromSuperview), (IMP)hook_removeFromSuperview);
    BPLOG("KeyBypass: UIView.removeFromSuperview hook %s",
          orig_removeFromSuper ? "OK" : "FAIL");
}

} /* namespace KeyBypass */
