/*
 * bypass_scanner.mm — KeyBypass v3.0 (Complete Rewrite)
 * ═══════════════════════════════════════════════════
 * Layer 6: Runtime Scanner — patch MỌI bool method trên non-system classes
 * Layer 7: Menu Finder — tìm và force-show menu views liên tục
 *
 * THAY ĐỔI SO VỚI v2.x:
 *   - Runtime: Mở rộng — patch MỌI bool method có tên auth-related
 *     + thêm patch class methods (không chỉ instance methods)
 *     + thêm patch properties qua KVC
 *   - Menu Finder: Viết lại hoàn toàn:
 *     + Scan ALL windows liên tục (không chỉ 4 lần)
 *     + Tìm MỌI non-system views, force unhide
 *     + Tìm singleton classes, set auth props, gọi show methods
 *     + Chạy 20 lần trong 60 giây đầu (đủ để cover mọi load timing)
 *     + Đánh dấu found views vào g_protectedViews
 */

#import "bypass.h"

// Types from bypass_hooks.mm
typedef void (*SetHiddenIMP)(id, SEL, BOOL);
typedef void (*SetAlphaIMP)(id, SEL, CGFloat);
typedef void (*RemoveFromSuperIMP)(id, SEL);

// Extern from bypass_hooks.mm
extern SetHiddenIMP orig_setHidden;
extern SetAlphaIMP orig_setAlpha;
extern RemoveFromSuperIMP orig_removeFromSuper;
extern NSMutableSet<NSNumber*>* getProtectedViews(void);

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 6: Runtime Scanner
#pragma mark - ═══════════════════════════════════════

static BOOL bp_hook_return_yes(id self, SEL _cmd) { return YES; }
static void bp_hook_return_void(id self, SEL _cmd) { }

/*
 * Kiểm tra selector name có liên quan đến auth không.
 * v3.0: Mở rộng patterns nhiều hơn.
 */
static BOOL bp_isAuthSelector(const char *sn) {
    if (!sn) return NO;
    NSString *lower = [[NSString stringWithUTF8String:sn] lowercaseString];
    if (!lower) return NO;

    static NSArray<NSString*> *patterns;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        patterns = @[
            // isXxx patterns
            @"isvalid", @"isauth", @"isverif", @"isactiv", @"islogin",
            @"islicens", @"ispremium", @"ispro", @"isvip", @"isunlock",
            @"ispaid", @"issubscri", @"isregist", @"isexpir", @"isenabl",
            @"isblock", @"isban", @"ischeck",

            // hasXxx patterns
            @"haskey", @"hasauth", @"haslicens", @"hasaccess", @"haspremium",
            @"hastoken", @"hassession", @"hasvip",

            // checkXxx/verifyXxx patterns
            @"checkkey", @"checkauth", @"checklicens", @"checkvalid",
            @"checksubscri", @"checkpremium", @"checkvip", @"checkdevice",
            @"verifykey", @"verifyauth", @"verifylicens", @"validatekey",
            @"validateauth", @"verifyhwid", @"verifydevice",

            // State patterns
            @"authenticated", @"authorized", @"verified", @"validated",
            @"licensed", @"activated", @"registered", @"subscribed",
            @"keyvalid", @"keyverif", @"keycheck", @"keyauth",

            // Callback patterns
            @"onkeyverif", @"onlicensecheck", @"onverif", @"onauth",
            @"authcallback", @"authresult", @"authsuccess",
            @"licenseverif", @"keyverif",

            // Show/Display key dialog patterns
            @"showkeydialog", @"showlicensedialog", @"showverifydialog",
            @"showauthdialog", @"showkeyinput", @"showkeyalert",
            @"showlogin", @"showpremium", @"showsubscri",
            @"requirekey", @"requirelicense", @"requireactivation",
            @"requireauth", @"requirelogin",

            // Response handling
            @"checkauthresponse", @"validateauth", @"authresponse",
            @"handleauthresponse", @"processauthresponse",
            @"handlelogin", @"processlogin", @"handleverif",

            // Generic
            @"needsauth", @"needskey", @"needslicense", @"needslogin",
            @"shouldshowkey", @"shouldshowlogin", @"shouldverify"
        ];
    });

    for (NSString *p in patterns) {
        if ([lower containsString:p]) return YES;
    }
    return NO;
}

namespace KeyBypass {

void scanAndPatchRuntime() {
    BPLOG("KeyBypass: Runtime scan starting...");
    int patched = 0;
    unsigned int classCount = 0;

    @try {
        Class *classes = objc_copyClassList(&classCount);
        if (!classes) return;

        for (unsigned int i = 0; i < classCount; i++) {
            Class cls = classes[i];
            if (!cls) continue;
            const char *name = class_getName(cls);
            if (!name || bp_isSystemClass(name)) continue;

            @try {
                // ── Instance methods ──
                unsigned int mc = 0;
                Method *methods = class_copyMethodList(cls, &mc);
                if (methods) {
                    for (unsigned int j = 0; j < mc; j++) {
                        SEL sel = method_getName(methods[j]);
                        const char *sn = sel_getName(sel);
                        if (!sn || !bp_isAuthSelector(sn)) continue;

                        char rt[8] = {0};
                        method_getReturnType(methods[j], rt, sizeof(rt));

                        if (rt[0] == 'B' || rt[0] == 'c' || rt[0] == 'i' || rt[0] == 'q') {
                            method_setImplementation(methods[j], (IMP)bp_hook_return_yes);
                            patched++;
                            BPLOG("KeyBypass RT: [%s -%s] → YES", name, sn);
                        } else if (rt[0] == 'v') {
                            NSString *sl = [[NSString stringWithUTF8String:sn] lowercaseString];
                            if ([sl containsString:@"show"]    || [sl containsString:@"present"] ||
                                [sl containsString:@"require"] || [sl containsString:@"display"] ||
                                [sl containsString:@"prompt"]  || [sl containsString:@"alert"]   ||
                                [sl containsString:@"login"]   || [sl containsString:@"block"]) {
                                method_setImplementation(methods[j], (IMP)bp_hook_return_void);
                                patched++;
                                BPLOG("KeyBypass RT: [%s -%s] → void (nop)", name, sn);
                            }
                        }
                    }
                    free(methods);
                }

                // ── Class methods ──
                Class metaCls = object_getClass(cls);
                if (metaCls) {
                    unsigned int cmc = 0;
                    Method *cMethods = class_copyMethodList(metaCls, &cmc);
                    if (cMethods) {
                        for (unsigned int j = 0; j < cmc; j++) {
                            SEL sel = method_getName(cMethods[j]);
                            const char *sn = sel_getName(sel);
                            if (!sn || !bp_isAuthSelector(sn)) continue;

                            char rt[8] = {0};
                            method_getReturnType(cMethods[j], rt, sizeof(rt));

                            if (rt[0] == 'B' || rt[0] == 'c' || rt[0] == 'i' || rt[0] == 'q') {
                                method_setImplementation(cMethods[j], (IMP)bp_hook_return_yes);
                                patched++;
                                BPLOG("KeyBypass RT: [%s +%s] → YES", name, sn);
                            }
                        }
                        free(cMethods);
                    }
                }
            } @catch (NSException *e) { continue; }
        }
        free(classes);
    } @catch (NSException *e) {}

    BPLOG("KeyBypass: Runtime scan done — %d patched", patched);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Layer 7: Menu Finder
#pragma mark - ═══════════════════════════════════════

/*
 * Lấy tất cả windows
 */
static NSArray<UIWindow*>* bp_getAllWindows(void) {
    NSMutableArray<UIWindow*> *all = [NSMutableArray array];
    @try {
        if (@available(iOS 15.0, *)) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]])
                    [all addObjectsFromArray:((UIWindowScene *)scene).windows];
            }
        }
        if (all.count == 0) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            [all addObjectsFromArray:[UIApplication sharedApplication].windows];
#pragma clang diagnostic pop
        }
    } @catch (NSException *e) {}
    return all;
}

/*
 * Tìm tất cả non-system views trong hierarchy
 */
static void bp_findNonSystemViews(UIView *view, NSMutableArray<UIView*> *found, int depth) {
    if (!view || depth > 20) return;

    @try {
        const char *cn = class_getName([view class]);
        if (cn && !bp_isSystemClass(cn)) {
            [found addObject:view];
        }
        for (UIView *sub in view.subviews) {
            bp_findNonSystemViews(sub, found, depth + 1);
        }
    } @catch (NSException *e) {}
}

/*
 * Tìm singleton instances và set auth properties + gọi show methods
 */
static void bp_patchSingletons(void) {
    unsigned int classCount = 0;
    Class *classes = objc_copyClassList(&classCount);
    if (!classes) return;

    // Auth properties to set YES
    static NSArray<NSString*> *authProps = nil;
    static dispatch_once_t t1;
    dispatch_once(&t1, ^{
        authProps = @[
            @"isActivated", @"isVerified", @"isLicensed", @"isPremium",
            @"isVIP", @"isUnlocked", @"isAuthorized", @"isAuthenticated",
            @"keyValid", @"isKeyValid", @"activated", @"verified",
            @"licensed", @"enabled", @"isEnabled", @"unlocked",
            @"premium", @"vip", @"authorized", @"authenticated",
            @"keyVerified", @"hasKey", @"hasValidKey", @"isLogged",
            @"isLoggedIn", @"isActive", @"isPaid", @"isSubscribed",
            @"valid", @"active", @"paid", @"subscribed",
            @"loggedIn", @"signedIn", @"registered"
        ];
    });

    // Singleton selectors
    SEL singletonSels[] = {
        @selector(sharedInstance), @selector(shared), @selector(instance),
        @selector(sharedManager), @selector(singleton), @selector(defaultInstance),
        @selector(sharedMenu), @selector(menu), @selector(manager),
        @selector(mainInstance), @selector(currentInstance), @selector(global),
        @selector(getShared), @selector(getInstance), @selector(getManager)
    };
    int numSels = sizeof(singletonSels) / sizeof(singletonSels[0]);

    // Show selectors
    SEL showSels[] = {
        @selector(show), @selector(showMenu), @selector(activate),
        @selector(enable), @selector(start), @selector(setup),
        @selector(showButton), @selector(showFloatingButton),
        @selector(createMenu), @selector(initMenu), @selector(loadMenu),
        @selector(display), @selector(open), @selector(toggle),
        @selector(showOverlay), @selector(showPanel), @selector(present),
        @selector(resume), @selector(restore), @selector(unhide),
        @selector(setVisible), @selector(makeVisible), @selector(bringToFront)
    };
    int numShowSels = sizeof(showSels) / sizeof(showSels[0]);

    int found = 0;

    for (unsigned int i = 0; i < classCount; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        const char *name = class_getName(cls);
        if (!name || bp_isSystemClass(name)) continue;

        // Tìm singleton instance
        id instance = nil;
        for (int s = 0; s < numSels; s++) {
            if ([cls respondsToSelector:singletonSels[s]]) {
                @try {
                    instance = ((id(*)(id, SEL))objc_msgSend)((id)cls, singletonSels[s]);
                    if (instance) break;
                } @catch (NSException *e) {}
            }
        }
        if (!instance) continue;

        BPLOG("KeyBypass MENU: Singleton [%s]", name);
        found++;

        // Set auth properties → YES
        for (NSString *prop in authProps) {
            @try {
                [instance setValue:@YES forKey:prop];
            } @catch (NSException *e) { /* Property doesn't exist */ }
        }

        // Gọi show/activate methods
        for (int s = 0; s < numShowSels; s++) {
            if ([instance respondsToSelector:showSels[s]]) {
                @try {
                    ((void(*)(id, SEL))objc_msgSend)(instance, showSels[s]);
                    BPLOG("KeyBypass MENU: Called [%s %s]", name, sel_getName(showSels[s]));
                } @catch (NSException *e) {}
            }
        }

        // Nếu là UIView → force show + protect
        if ([instance isKindOfClass:[UIView class]]) {
            UIView *v = (UIView *)instance;
            dispatch_async(dispatch_get_main_queue(), ^{
                v.hidden = NO;
                if (orig_setAlpha) orig_setAlpha(v, @selector(setAlpha:), 1.0f);
                else v.alpha = 1.0f;
                v.userInteractionEnabled = YES;
                // Đánh dấu protected
                [getProtectedViews() addObject:@((uintptr_t)v)];
            });
        }
    }

    free(classes);
    BPLOG("KeyBypass MENU: Found %d singletons", found);
}

/*
 * Tìm và force-show non-system views trên tất cả windows
 */
static void bp_forceShowMenuViews(void) {
    NSArray<UIWindow*> *windows = bp_getAllWindows();
    NSMutableArray<UIView*> *nonSystemViews = [NSMutableArray array];

    for (UIWindow *w in windows) {
        bp_findNonSystemViews(w, nonSystemViews, 0);
    }

    int unhidden = 0;
    for (UIView *view in nonSystemViews) {
        @try {
            if (view.hidden || view.alpha < 0.01f) {
                CGSize sz = view.frame.size;
                BOOL isSmallButton = (sz.width >= 20 && sz.width <= 120 &&
                                      sz.height >= 20 && sz.height <= 120);
                BOOL isMediumPanel = (sz.width > 100 && sz.height > 100 &&
                                      sz.width < 500 && sz.height < 500);

                if (isSmallButton || isMediumPanel) {
                    const char *cn = class_getName([view class]);
                    BPLOG("KeyBypass MENU: Force-showing [%{public}s] (%.0fx%.0f)",
                          cn, sz.width, sz.height);

                    // Bypass our own hook to actually set hidden=NO
                    if (orig_setHidden) orig_setHidden(view, @selector(setHidden:), NO);
                    else view.hidden = NO;

                    if (orig_setAlpha) orig_setAlpha(view, @selector(setAlpha:), 1.0f);
                    else view.alpha = 1.0f;

                    view.userInteractionEnabled = YES;

                    // Đánh dấu protected
                    [getProtectedViews() addObject:@((uintptr_t)view)];
                    unhidden++;
                }
            }
        } @catch (NSException *e) {}
    }

    if (unhidden > 0) {
        BPLOG("KeyBypass MENU: Force-showed %d views", unhidden);
    }
}

/*
 * Xoá blocking key views (giữ lại từ v2.x nhưng simplied)
 */
static BOOL bp_isBlockingKeyView(UIView *view) {
    if (!view || view.hidden || view.alpha < 0.01f) return NO;

    @try {
        CGRect screenBounds = [UIScreen mainScreen].bounds;
        CGFloat screenArea = screenBounds.size.width * screenBounds.size.height;
        CGFloat viewArea = view.frame.size.width * view.frame.size.height;
        if (viewArea < screenArea * 0.3) return NO;

        // Tìm text fields và key-related text
        NSMutableArray<UIView*> *stack = [NSMutableArray arrayWithObject:view];
        BOOL hasTextField = NO, hasKeyText = NO;

        while (stack.count > 0) {
            UIView *cur = stack.lastObject;
            [stack removeLastObject];

            if ([cur isKindOfClass:[UITextField class]]) {
                hasTextField = YES;
                UITextField *tf = (UITextField *)cur;
                if (bp_matchesKeyPattern(tf.placeholder) || bp_matchesKeyPattern(tf.text))
                    hasKeyText = YES;
            }
            if ([cur isKindOfClass:[UILabel class]]) {
                if (bp_matchesKeyPattern(((UILabel *)cur).text)) hasKeyText = YES;
            }
            if ([cur isKindOfClass:[UIButton class]]) {
                if (bp_matchesKeyPattern(((UIButton *)cur).currentTitle)) hasKeyText = YES;
            }
            for (UIView *sub in cur.subviews) [stack addObject:sub];
        }

        if (hasTextField && hasKeyText) return YES;
        if (hasKeyText && viewArea > screenArea * 0.7) return YES;
    } @catch (NSException *e) {}

    return NO;
}

static void bp_removeKeyViews(void) {
    @try {
        NSArray<UIWindow*> *windows = bp_getAllWindows();
        for (UIWindow *w in windows) {
            for (UIView *v in [w.subviews reverseObjectEnumerator]) {
                if (bp_isBlockingKeyView(v)) {
                    BPLOG("KeyBypass KEY: Removing key view");
                    if (orig_setHidden) orig_setHidden(v, @selector(setHidden:), YES);
                    else v.hidden = YES;
                    if (orig_removeFromSuper) orig_removeFromSuper(v, @selector(removeFromSuperview));
                    else [v removeFromSuperview];
                }
            }
        }
    } @catch (NSException *e) {}
}

/*
 * Menu Finder — Main Entry
 * Chạy 20 lần trong 60 giây đầu, bao phủ mọi timing
 */
void startMenuFinder() {
    BPLOG("KeyBypass: Starting Menu Finder (20 passes over 60s)");

    // Timing: 0, 1, 2, 3, 4, 5, 7, 9, 12, 15, 18, 22, 26, 30, 35, 40, 45, 50, 55, 60
    int delays[] = {0, 1, 2, 3, 4, 5, 7, 9, 12, 15, 18, 22, 26, 30, 35, 40, 45, 50, 55, 60};
    int numDelays = sizeof(delays) / sizeof(delays[0]);

    for (int i = 0; i < numDelays; i++) {
        int delay = delays[i];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            @autoreleasepool {
                BPLOG("KeyBypass FINDER: Pass at %ds", delay);

                // 1. Xoá key views
                bp_removeKeyViews();

                // 2. Tìm và show menu views
                bp_forceShowMenuViews();

                // 3. Patch singletons (mỗi 5 giây)
                if (delay % 5 == 0 || delay <= 5) {
                    bp_patchSingletons();
                }

                // 4. Dismiss presented key alerts
                @try {
                    for (UIWindow *w in bp_getAllWindows()) {
                        UIViewController *root = w.rootViewController;
                        if (!root) continue;
                        UIViewController *presented = root.presentedViewController;
                        while (presented) {
                            UIViewController *next = presented.presentedViewController;
                            if ([presented isKindOfClass:[UIAlertController class]]) {
                                UIAlertController *alert = (UIAlertController *)presented;
                                if (bp_matchesKeyPattern(alert.title) ||
                                    bp_matchesKeyPattern(alert.message)) {
                                    [presented dismissViewControllerAnimated:NO completion:nil];
                                    break;
                                }
                            }
                            presented = next;
                        }
                    }
                } @catch (NSException *e) {}
            }
        });
    }
}

} /* namespace KeyBypass */
