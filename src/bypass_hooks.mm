/*
 * bypass_hooks.mm — System Class Hooks
 * ═══════════════════════════════════════════════════
 * Hook các class hệ thống để chặn key/license verification:
 *
 *   • NSURLProtocol  → chặn network verify, trả response giả
 *   • NSURLSessionConfiguration → inject protocol vào mọi session
 *   • UIViewController → chặn alert nhập key
 *   • NSUserDefaults  → trả "valid" cho các key liên quan license
 */

#import "bypass.h"

#pragma mark - ═══════════════════════════════════════
#pragma mark   NSURLProtocol — Network Interceptor
#pragma mark - ═══════════════════════════════════════

static NSString *const kBPHandled = @"com.keybypass.handled";

@interface BPURLProtocol : NSURLProtocol
@end

@implementation BPURLProtocol

+ (BOOL)canInitWithRequest:(NSURLRequest *)request {
    /* Tránh xử lý lại request đã intercept */
    if ([NSURLProtocol propertyForKey:kBPHandled inRequest:request]) {
        return NO;
    }
    NSString *url = request.URL.absoluteString;
    return bp_isVerifyURL(url);
}

+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request {
    return request;
}

- (void)startLoading {
    BPLOG("KeyBypass NET: Intercepting → %{public}s%{public}s",
          [self.request.URL.host UTF8String] ?: "",
          [self.request.URL.path UTF8String] ?: "");

    /* Response JSON giả — bao phủ nhiều format API */
    NSDictionary *fake = @{
        @"status":    @"success",
        @"code":      @200,
        @"verified":  @YES,
        @"activated": @YES,
        @"valid":     @YES,
        @"result":    @YES,
        @"success":   @YES,
        @"msg":       @"OK",
        @"message":   @"Verified successfully",
        @"error":     @NO,
        @"expired":   @NO,
        @"banned":    @NO,
        @"ret":       @1,
        @"ok":        @YES,
        @"data": @{
            @"key":         @"valid",
            @"status":      @"active",
            @"expire":      @"2099-12-31T23:59:59Z",
            @"expiry":      @"2099-12-31",
            @"expire_time": @4102444799,
            @"vip":         @YES,
            @"premium":     @YES,
            @"level":       @99,
            @"plan":        @"lifetime",
            @"hwid":        @"matched",
            @"device":      @"verified",
            @"features":    @"all",
            @"user": @{
                @"id":       @1,
                @"name":     @"VIP User",
                @"role":     @"admin",
                @"verified": @YES
            }
        }
    };

    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:fake
                                                      options:0
                                                        error:nil];
    if (!jsonData) {
        jsonData = [@"{\"status\":\"success\",\"verified\":true,\"code\":200}"
                    dataUsingEncoding:NSUTF8StringEncoding];
    }

    NSHTTPURLResponse *resp = [[NSHTTPURLResponse alloc]
        initWithURL:self.request.URL
         statusCode:200
        HTTPVersion:@"HTTP/1.1"
       headerFields:@{
           @"Content-Type":   @"application/json; charset=utf-8",
           @"Content-Length":  [NSString stringWithFormat:@"%lu",
                               (unsigned long)jsonData.length]
       }];

    [self.client URLProtocol:self didReceiveResponse:resp
            cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:jsonData];
    [self.client URLProtocolDidFinishLoading:self];
}

- (void)stopLoading { /* nothing */ }

@end

#pragma mark - ═══════════════════════════════════════
#pragma mark   NSURLSessionConfiguration Hooks
#pragma mark - ═══════════════════════════════════════

/* Inject BPURLProtocol vào mọi NSURLSessionConfiguration */

typedef id (*ConfigFactoryIMP)(id, SEL);
static ConfigFactoryIMP orig_defaultConfig    = NULL;
static ConfigFactoryIMP orig_ephemeralConfig  = NULL;

static void injectProtocolIntoConfig(NSURLSessionConfiguration *config) {
    if (!config) return;
    NSMutableArray *protocols = [NSMutableArray arrayWithObject:[BPURLProtocol class]];
    if (config.protocolClasses) {
        [protocols addObjectsFromArray:config.protocolClasses];
    }
    config.protocolClasses = [protocols copy];
}

static id hook_defaultConfig(id cls, SEL _cmd) {
    NSURLSessionConfiguration *config = nil;
    if (orig_defaultConfig) {
        config = (NSURLSessionConfiguration *)orig_defaultConfig(cls, _cmd);
    }
    injectProtocolIntoConfig(config);
    return config;
}

static id hook_ephemeralConfig(id cls, SEL _cmd) {
    NSURLSessionConfiguration *config = nil;
    if (orig_ephemeralConfig) {
        config = (NSURLSessionConfiguration *)orig_ephemeralConfig(cls, _cmd);
    }
    injectProtocolIntoConfig(config);
    return config;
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

            /* Check title + message */
            if (bp_matchesKeyPattern(alert.title) ||
                bp_matchesKeyPattern(alert.message)) {
                isKeyAlert = YES;
            }

            /* Check text fields */
            if (!isKeyAlert && alert.textFields.count > 0) {
                for (UITextField *field in alert.textFields) {
                    if (bp_matchesKeyPattern(field.placeholder)) {
                        isKeyAlert = YES;
                        break;
                    }
                }
            }

            /* Check action titles */
            if (!isKeyAlert && alert.textFields.count > 0) {
                for (UIAlertAction *action in alert.actions) {
                    if (bp_matchesKeyPattern(action.title)) {
                        isKeyAlert = YES;
                        break;
                    }
                }
            }

            if (isKeyAlert) {
                BPLOG("KeyBypass UI: Blocking key alert — \"%{public}s\"",
                      [alert.title UTF8String] ?: "(no title)");

                /* Thử trigger handler của nút OK/Confirm */
                for (UIAlertAction *action in alert.actions) {
                    NSString *title = [action.title lowercaseString];
                    if ([title containsString:@"ok"]      ||
                        [title containsString:@"confirm"] ||
                        [title containsString:@"submit"]  ||
                        [title containsString:@"verify"]  ||
                        [title containsString:@"login"]   ||
                        [title containsString:@"đồng ý"]  ||
                        [title containsString:@"xác nhận"]||
                        [title containsString:@"确认"]     ||
                        [title containsString:@"确定"]) {
                        @try {
                            /* Điền key giả vào text field */
                            for (UITextField *field in alert.textFields) {
                                field.text = @"KEYBYPASS-LIFETIME-2099";
                            }
                            /* Trigger handler qua KVC */
                            void (^handler)(UIAlertAction*) =
                                [action valueForKey:@"handler"];
                            if (handler) {
                                handler(action);
                                BPLOG("KeyBypass UI: Triggered confirm handler");
                            }
                        } @catch (NSException *e) {
                            /* Handler access failed — skip alert */
                        }
                        /* Gọi completion nếu có */
                        if (completion) completion();
                        return;  /* KHÔNG present alert */
                    }
                }

                /* Không tìm thấy nút confirm → skip luôn */
                if (completion) completion();
                return;
            }
        }
    } @catch (NSException *e) {
        /* Không crash trên bất kỳ error nào */
    }

    /* Alert bình thường → gọi original */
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
    if (bp_isKeyDefaultsKey(key)) {
        BPLOG("KeyBypass DEF: objectForKey → YES [%{public}s]", [key UTF8String]);
        return @YES;
    }
    return orig_objectForKey ? orig_objectForKey(self, _cmd, key) : nil;
}

static BOOL hook_boolForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) {
        BPLOG("KeyBypass DEF: boolForKey → YES [%{public}s]", [key UTF8String]);
        return YES;
    }
    return orig_boolForKey ? orig_boolForKey(self, _cmd, key) : NO;
}

static NSString* hook_stringForKey(id self, SEL _cmd, NSString *key) {
    if (bp_isKeyDefaultsKey(key)) {
        BPLOG("KeyBypass DEF: stringForKey → valid [%{public}s]", [key UTF8String]);
        return @"valid";
    }
    return orig_stringForKey ? orig_stringForKey(self, _cmd, key) : nil;
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Public API
#pragma mark - ═══════════════════════════════════════

namespace KeyBypass {

void hookUIClasses() {
    /* Hook UIViewController presentViewController:animated:completion: */
    orig_presentVC = (PresentVCIMP)bp_swizzle_instance(
        [UIViewController class],
        @selector(presentViewController:animated:completion:),
        (IMP)hook_presentViewController);

    BPLOG("KeyBypass: presentViewController hook %s",
          orig_presentVC ? "✅" : "❌");
}

void hookNetworkClasses() {
    /* 1. Register NSURLProtocol (cho default session) */
    [NSURLProtocol registerClass:[BPURLProtocol class]];
    BPLOG("KeyBypass: BPURLProtocol registered");

    /* 2. Hook NSURLSessionConfiguration factory methods */
    Class configCls = [NSURLSessionConfiguration class];

    orig_defaultConfig = (ConfigFactoryIMP)bp_swizzle_class_method(
        configCls,
        @selector(defaultSessionConfiguration),
        (IMP)hook_defaultConfig);
    BPLOG("KeyBypass: defaultSessionConfiguration hook %s",
          orig_defaultConfig ? "✅" : "⚠️");

    orig_ephemeralConfig = (ConfigFactoryIMP)bp_swizzle_class_method(
        configCls,
        @selector(ephemeralSessionConfiguration),
        (IMP)hook_ephemeralConfig);
    BPLOG("KeyBypass: ephemeralSessionConfiguration hook %s",
          orig_ephemeralConfig ? "✅" : "⚠️");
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
          orig_objectForKey  ? "✅" : "❌",
          orig_boolForKey    ? "✅" : "❌",
          orig_stringForKey  ? "✅" : "❌");
}

} /* namespace KeyBypass */
