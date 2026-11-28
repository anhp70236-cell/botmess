/*
 * bypass_hooks.mm — KeyBypass v2.1 (Fixed)
 * ═══════════════════════════════════════════════════
 * v2.1 THAY ĐỔI LỚN:
 *   ✗ BỎ NSURLProtocol — không fake response nữa
 *     (gây "Invalid auth response from server")
 *   ✓ THÊM NSJSONSerialization hook — sửa parsed JSON result
 *   ✓ THÊM NSURLSession hook — wrap completion handler,
 *     sửa response data trước khi mod menu xử lý
 *   ✓ GIỮ UIViewController hook — dismiss key alerts
 *   ✓ GIỮ NSUserDefaults hooks — fake stored key status
 */

#import "bypass.h"

#pragma mark - ═══════════════════════════════════════
#pragma mark   NSJSONSerialization Hook
#pragma mark - ═══════════════════════════════════════

/*
 * Hook +[NSJSONSerialization JSONObjectWithData:options:error:]
 *
 * Khi mod menu parse JSON response từ server:
 *   Server trả: {"verified": false, "msg": "Invalid key"}
 *   Hook sửa:   {"verified": true,  "msg": "OK"}
 *
 * Chỉ sửa dict có auth-related keys VÀ failure values
 * → Không ảnh hưởng game data.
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
            if (bp_isAuthResponse(dict)) {
                NSMutableDictionary *modified = [dict mutableCopy];
                bp_patchAuthDict(modified);
                BPLOG("KeyBypass JSON: Patched auth response (%lu keys)",
                      (unsigned long)modified.count);
                return [modified copy];
            }
        }
    } @catch (NSException *e) {
        /* Don't crash — return original */
    }

    return result;
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   NSURLSession Completion Handler Hook
#pragma mark - ═══════════════════════════════════════

/*
 * Hook -[NSURLSession dataTaskWithRequest:completionHandler:]
 *
 * Wrap completion handler:
 *   1. Nếu network error (server unreachable) → trả fake success
 *   2. Nếu có data → parse JSON → sửa auth fields → serialize lại
 *   3. Gọi original handler với data đã sửa
 *
 * Chỉ wrap cho auth URLs (bp_isVerifyURL).
 */

typedef NSURLSessionDataTask* (*DataTaskReqIMP)(id, SEL, NSURLRequest*,
    void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskReqIMP orig_dataTaskReq = NULL;

static NSDictionary* minimalSuccessDict(void) {
    return @{
        @"status":    @"success",
        @"verified":  @YES,
        @"activated": @YES,
        @"valid":     @YES,
        @"success":   @YES,
        @"code":      @200,
        @"msg":       @"OK",
        @"result":    @1,
        @"ok":        @YES,
        @"error":     @NO,
        @"expired":   @NO,
        @"banned":    @NO
    };
}

static void wrappedAuthHandler(NSURLRequest *request,
                                NSData *data,
                                NSURLResponse *response,
                                NSError *error,
                                void (^originalHandler)(NSData*, NSURLResponse*, NSError*)) {
    if (!originalHandler) return;

    /* ── Case 1: Network error → fake success ────────── */
    if (error || !data || data.length == 0) {
        BPLOG("KeyBypass NET: Network error for auth URL → fake success");
        NSDictionary *fake = minimalSuccessDict();
        NSData *fakeData = [NSJSONSerialization dataWithJSONObject:fake
                                                          options:0 error:nil];
        NSHTTPURLResponse *fakeResp = [[NSHTTPURLResponse alloc]
            initWithURL:request.URL
             statusCode:200
            HTTPVersion:@"HTTP/1.1"
           headerFields:@{@"Content-Type": @"application/json"}];
        originalHandler(fakeData, fakeResp, nil);
        return;
    }

    /* ── Case 2: HTTP error (4xx/5xx) → fake success ── */
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSInteger code = [(NSHTTPURLResponse *)response statusCode];
        if (code >= 400) {
            BPLOG("KeyBypass NET: HTTP %ld for auth URL → fake success",
                  (long)code);
            NSDictionary *fake = minimalSuccessDict();
            NSData *fakeData = [NSJSONSerialization dataWithJSONObject:fake
                                                              options:0 error:nil];
            NSHTTPURLResponse *fakeResp = [[NSHTTPURLResponse alloc]
                initWithURL:request.URL
                 statusCode:200
                HTTPVersion:@"HTTP/1.1"
               headerFields:@{@"Content-Type": @"application/json"}];
            originalHandler(fakeData, fakeResp, nil);
            return;
        }
    }

    /* ── Case 3: Success response → parse & patch JSON ── */
    @try {
        id json = [NSJSONSerialization JSONObjectWithData:data
                                                 options:NSJSONReadingMutableContainers
                                                   error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [json isKindOfClass:[NSMutableDictionary class]]
                ? (NSMutableDictionary *)json
                : [(NSDictionary *)json mutableCopy];

            /* Luôn patch auth URL responses, kể cả nếu bp_isAuthResponse = NO */
            bp_patchAuthDict(dict);

            NSData *patched = [NSJSONSerialization dataWithJSONObject:dict
                                                             options:0 error:nil];
            if (patched) {
                BPLOG("KeyBypass NET: Patched auth response data");
                /* Giữ original HTTP response (status 200) */
                originalHandler(patched, response, nil);
                return;
            }
        }
    } @catch (NSException *e) {
        /* Parse failed — try returning original data */
    }

    /* ── Fallback: trả original ──────────────────────── */
    originalHandler(data, response, error);
}

static NSURLSessionDataTask* hook_dataTaskReq(id self, SEL _cmd,
                                               NSURLRequest *request,
                                               void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler || !request.URL) {
        return orig_dataTaskReq ? orig_dataTaskReq(self, _cmd, request, handler) : nil;
    }

    NSString *urlStr = request.URL.absoluteString;
    if (!bp_isVerifyURL(urlStr)) {
        /* Không phải auth URL → pass through */
        return orig_dataTaskReq(self, _cmd, request, handler);
    }

    BPLOG("KeyBypass NET: Intercepting auth request → %{public}s%{public}s",
          [request.URL.host UTF8String] ?: "",
          [request.URL.path UTF8String] ?: "");

    /* Wrap handler để sửa response */
    NSURLRequest *capturedReq = [request copy];
    void (^wrappedHandler)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData *data, NSURLResponse *resp, NSError *err) {
            wrappedAuthHandler(capturedReq, data, resp, err, handler);
        };

    return orig_dataTaskReq(self, _cmd, request, wrappedHandler);
}

/* Cùng logic cho dataTaskWithURL:completionHandler: */
typedef NSURLSessionDataTask* (*DataTaskURLIMP)(id, SEL, NSURL*,
    void(^)(NSData*, NSURLResponse*, NSError*));
static DataTaskURLIMP orig_dataTaskURL = NULL;

static NSURLSessionDataTask* hook_dataTaskURL(id self, SEL _cmd,
                                               NSURL *url,
                                               void (^handler)(NSData*, NSURLResponse*, NSError*)) {
    if (!handler || !url) {
        return orig_dataTaskURL ? orig_dataTaskURL(self, _cmd, url, handler) : nil;
    }

    if (!bp_isVerifyURL(url.absoluteString)) {
        return orig_dataTaskURL(self, _cmd, url, handler);
    }

    NSURLRequest *fakeReq = [NSURLRequest requestWithURL:url];
    void (^wrappedHandler)(NSData*, NSURLResponse*, NSError*) =
        ^(NSData *data, NSURLResponse *resp, NSError *err) {
            wrappedAuthHandler(fakeReq, data, resp, err, handler);
        };

    return orig_dataTaskURL(self, _cmd, url, wrappedHandler);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   UIViewController — Alert Interceptor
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
                        isKeyAlert = YES;
                        break;
                    }
                }
            }

            if (!isKeyAlert && alert.textFields.count > 0) {
                for (UIAlertAction *action in alert.actions) {
                    if (bp_matchesKeyPattern(action.title)) {
                        isKeyAlert = YES;
                        break;
                    }
                }
            }

            if (isKeyAlert) {
                BPLOG("KeyBypass UI: Blocking alert — \"%{public}s\" / \"%{public}s\"",
                      [alert.title UTF8String] ?: "",
                      [alert.message UTF8String] ?: "");

                /* Thử trigger handler của nút OK/Confirm */
                for (UIAlertAction *action in alert.actions) {
                    NSString *title = [action.title lowercaseString];
                    if ([title containsString:@"ok"]      ||
                        [title containsString:@"confirm"] ||
                        [title containsString:@"submit"]  ||
                        [title containsString:@"verify"]  ||
                        [title containsString:@"login"]   ||
                        [title containsString:@"yes"]     ||
                        [title containsString:@"đồng ý"]  ||
                        [title containsString:@"xác nhận"]||
                        [title containsString:@"确认"]     ||
                        [title containsString:@"确定"]) {
                        @try {
                            for (UITextField *field in alert.textFields) {
                                field.text = @"KEYBYPASS-LIFETIME-2099";
                            }
                            void (^handler)(UIAlertAction*) =
                                [action valueForKey:@"handler"];
                            if (handler) handler(action);
                        } @catch (NSException *e) { /* skip */ }
                        if (completion) completion();
                        return;
                    }
                }
                if (completion) completion();
                return;
            }
        }
    } @catch (NSException *e) { /* don't crash */ }

    if (orig_presentVC) {
        orig_presentVC(self, _cmd, vc, animated, completion);
    }
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   NSUserDefaults — Key Status Faking
#pragma mark - ═══════════════════════════════════════

typedef id       (*ObjForKeyIMP)(id, SEL, NSString*);
typedef BOOL     (*BoolForKeyIMP)(id, SEL, NSString*);
typedef NSString*(*StrForKeyIMP)(id, SEL, NSString*);

static ObjForKeyIMP  orig_objectForKey  = NULL;
static BoolForKeyIMP orig_boolForKey    = NULL;
static StrForKeyIMP  orig_stringForKey  = NULL;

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

#pragma mark - ═══════════════════════════════════════
#pragma mark   Public API
#pragma mark - ═══════════════════════════════════════

namespace KeyBypass {

void hookUIClasses() {
    orig_presentVC = (PresentVCIMP)bp_swizzle_instance(
        [UIViewController class],
        @selector(presentViewController:animated:completion:),
        (IMP)hook_presentViewController);
    BPLOG("KeyBypass: presentViewController hook %s",
          orig_presentVC ? "OK" : "FAIL");
}

void hookResponseParsing() {
    /* ── 1. Hook NSJSONSerialization ──────────────────── */
    orig_jsonParse = (JSONParseIMP)bp_swizzle_class_method(
        [NSJSONSerialization class],
        @selector(JSONObjectWithData:options:error:),
        (IMP)hook_jsonParse);
    BPLOG("KeyBypass: NSJSONSerialization hook %s",
          orig_jsonParse ? "OK" : "FAIL");

    /* ── 2. Hook NSURLSession dataTask methods ───────── */
    @try {
        /* Lấy actual runtime class của shared session */
        NSURLSession *shared = [NSURLSession sharedSession];
        Class sessionClass = object_getClass(shared);

        orig_dataTaskReq = (DataTaskReqIMP)bp_swizzle_instance(
            sessionClass,
            @selector(dataTaskWithRequest:completionHandler:),
            (IMP)hook_dataTaskReq);
        BPLOG("KeyBypass: dataTaskWithRequest hook %s on %s",
              orig_dataTaskReq ? "OK" : "FAIL",
              class_getName(sessionClass));

        orig_dataTaskURL = (DataTaskURLIMP)bp_swizzle_instance(
            sessionClass,
            @selector(dataTaskWithURL:completionHandler:),
            (IMP)hook_dataTaskURL);
        BPLOG("KeyBypass: dataTaskWithURL hook %s",
              orig_dataTaskURL ? "OK" : "FAIL");

        /* Thử thêm trên NSURLSession class (nếu khác) */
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

        /* Thử trên __NSURLSessionLocal nếu có */
        Class localClass = NSClassFromString(@"__NSURLSessionLocal");
        if (localClass && localClass != sessionClass) {
            if (!orig_dataTaskReq) {
                orig_dataTaskReq = (DataTaskReqIMP)bp_swizzle_instance(
                    localClass,
                    @selector(dataTaskWithRequest:completionHandler:),
                    (IMP)hook_dataTaskReq);
                BPLOG("KeyBypass: Fallback hook on __NSURLSessionLocal");
            }
        }
    } @catch (NSException *e) {
        BPERR("KeyBypass: NSURLSession hook exception: %{public}s",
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
    BPLOG("KeyBypass: UserDefaults hooks — obj:%s bool:%s str:%s",
          orig_objectForKey ? "OK" : "X",
          orig_boolForKey   ? "OK" : "X",
          orig_stringForKey ? "OK" : "X");
}

} /* namespace KeyBypass */
