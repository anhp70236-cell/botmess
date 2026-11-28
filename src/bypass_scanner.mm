/*
 * bypass_scanner.mm — KeyBypass v2.2 (Menu Activation)
 * ═══════════════════════════════════════════════════
 * v2.2 THÊM:
 *   ✓ hookWindowAddSubview — bắt & xoá key views ngay khi add
 *   ✓ startEarlyScanner — scan UI 1s sau constructor (không chờ)
 *   ✓ activateHiddenMenus — tìm mod menu classes, set auth=YES,
 *     gọi show methods, unhide menu views
 *   ✓ patchMenuSingletons — tìm singleton instances, set properties
 *   ✓ recursivelyUnhideMenuViews — tìm hidden views, force show
 */

#import "bypass.h"
#import <cstring>

#pragma mark - ═══════════════════════════════════════
#pragma mark   Runtime Class Scanner
#pragma mark - ═══════════════════════════════════════

static BOOL bp_hook_return_yes(id self, SEL _cmd) { return YES; }
static void bp_hook_return_void(id self, SEL _cmd) { }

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
            if (!name || !bp_isNonSystemClass(name)) continue;

            @try {
                unsigned int mc = 0;
                Method *methods = class_copyMethodList(cls, &mc);
                if (!methods) continue;

                for (unsigned int j = 0; j < mc; j++) {
                    SEL sel = method_getName(methods[j]);
                    const char *sn = sel_getName(sel);
                    if (!sn || !bp_isVerifySelector(sn)) continue;

                    char rt[8] = {0};
                    method_getReturnType(methods[j], rt, sizeof(rt));

                    if (rt[0] == 'B' || rt[0] == 'c' || rt[0] == 'i' || rt[0] == 'q') {
                        method_setImplementation(methods[j], (IMP)bp_hook_return_yes);
                        patched++;
                        BPLOG("KeyBypass RT: [%s %s] → YES", name, sn);
                    } else if (rt[0] == 'v') {
                        NSString *sl = [[NSString stringWithUTF8String:sn] lowercaseString];
                        if ([sl containsString:@"show"]  || [sl containsString:@"present"] ||
                            [sl containsString:@"require"]|| [sl containsString:@"display"] ||
                            [sl containsString:@"prompt"] || [sl containsString:@"alert"]) {
                            method_setImplementation(methods[j], (IMP)bp_hook_return_void);
                            patched++;
                        }
                    }
                }
                free(methods);
            } @catch (NSException *e) { continue; }
        }
        free(classes);
    } @catch (NSException *e) {}

    BPLOG("KeyBypass: Runtime scan done — %d patched", patched);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   UIWindow addSubview Hook
#pragma mark - ═══════════════════════════════════════

/*
 * Hook -[UIWindow addSubview:]
 * Khi mod menu add key input view vào window → phát hiện và xoá.
 * Dùng dispatch_after để không block addSubview (tránh crash).
 */

static BOOL isBlockingKeyView(UIView *view);  /* forward decl */

static void (*orig_winAddSubview)(id, SEL, UIView*) = NULL;

static void hook_winAddSubview(id self, SEL _cmd, UIView *view) {
    /* Luôn gọi original trước */
    if (orig_winAddSubview) orig_winAddSubview(self, _cmd, view);

    if (!view) return;

    /* Check async sau 0.3s — cho view load xong content */
    __weak UIView *weakView = view;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        UIView *v = weakView;
        if (!v || !v.superview) return;
        if (isBlockingKeyView(v)) {
            BPLOG("KeyBypass WIN: Removing key view from window [%{public}s]",
                  [NSStringFromClass([v class]) UTF8String]);
            v.hidden = YES;
            [v removeFromSuperview];
        }
    });
}

void hookWindowAddSubview() {
    orig_winAddSubview = (void(*)(id, SEL, UIView*))bp_swizzle_instance(
        [UIWindow class],
        @selector(addSubview:),
        (IMP)hook_winAddSubview);
    BPLOG("KeyBypass: UIWindow.addSubview hook %s",
          orig_winAddSubview ? "OK" : "FAIL");
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Blocking Key View Detection
#pragma mark - ═══════════════════════════════════════

static BOOL isBlockingKeyView(UIView *view) {
    if (!view || view.hidden || view.alpha < 0.01f) return NO;

    @try {
        CGRect screenBounds = [UIScreen mainScreen].bounds;
        CGFloat screenArea = screenBounds.size.width * screenBounds.size.height;
        CGRect frame = view.frame;
        CGFloat viewArea = frame.size.width * frame.size.height;
        if (viewArea < screenArea * 0.3) return NO;

        NSMutableArray<UIView*> *stack = [NSMutableArray arrayWithObject:view];
        BOOL hasTextField = NO;
        BOOL hasKeyText   = NO;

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
            if ([cur isKindOfClass:[UITextView class]]) {
                if (bp_matchesKeyPattern(((UITextView *)cur).text)) hasKeyText = YES;
            }

            for (UIView *sub in cur.subviews) [stack addObject:sub];
        }

        if (hasTextField && hasKeyText) return YES;
        if (hasKeyText && viewArea > screenArea * 0.7) return YES;
    } @catch (NSException *e) {}

    return NO;
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Window / View Utilities
#pragma mark - ═══════════════════════════════════════

static NSArray<UIWindow*>* getAllWindows(void) {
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

#pragma mark - ═══════════════════════════════════════
#pragma mark   Hidden Menu View Detection & Unhiding
#pragma mark - ═══════════════════════════════════════

/*
 * Kiểm tra view ẩn có phải menu element không.
 * Criteria: hidden + non-system class + (small size OR gesture recognizers OR menu classname)
 */
static BOOL isHiddenMenuView(UIView *view) {
    if (!view) return NO;
    if (!view.hidden && view.alpha > 0.01f) return NO;  /* Phải đang ẩn */

    const char *cn = class_getName([view class]);
    if (!cn || !bp_isNonSystemClass(cn)) return NO;

    /* Menu class name → chắc chắn */
    if (bp_isMenuClassName(cn)) return YES;

    CGSize sz = view.frame.size;

    /* Small view (button-like, 25-100px) + has gesture → likely menu button */
    if (sz.width >= 25 && sz.width <= 100 && sz.height >= 25 && sz.height <= 100) {
        if (view.gestureRecognizers.count > 0) return YES;
        return YES;  /* Small hidden non-system view → likely menu button */
    }

    /* Medium/large view with gesture recognizers → likely menu panel */
    if (view.gestureRecognizers.count > 0 && sz.width > 50 && sz.height > 50) {
        return YES;
    }

    return NO;
}

static void recursivelyUnhideMenuViews(UIView *view) {
    if (!view) return;

    if (isHiddenMenuView(view)) {
        BPLOG("KeyBypass MENU: Unhiding [%{public}s] (%.0fx%.0f)",
              class_getName([view class]),
              view.frame.size.width, view.frame.size.height);
        view.hidden = NO;
        view.alpha = 1.0f;
        view.userInteractionEnabled = YES;
    }

    for (UIView *sub in view.subviews) {
        recursivelyUnhideMenuViews(sub);
    }
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   Menu Singleton Activation
#pragma mark - ═══════════════════════════════════════

/*
 * Tìm mod menu classes → lấy singleton → set auth properties → gọi show.
 */
static void patchMenuSingletons(void) {
    unsigned int classCount = 0;
    Class *classes = objc_copyClassList(&classCount);
    if (!classes) return;

    /* Auth property names to set YES */
    static NSArray<NSString*> *authProps = nil;
    static dispatch_once_t t;
    dispatch_once(&t, ^{
        authProps = @[
            @"isActivated", @"isVerified", @"isLicensed", @"isPremium",
            @"isVIP", @"isUnlocked", @"isAuthorized", @"isAuthenticated",
            @"keyValid", @"isKeyValid", @"activated", @"verified",
            @"licensed", @"enabled", @"isEnabled", @"unlocked",
            @"premium", @"vip", @"authorized", @"authenticated",
            @"keyVerified", @"hasKey", @"hasValidKey"
        ];
    });

    /* Singleton selectors to try */
    SEL singletonSels[] = {
        @selector(sharedInstance), @selector(shared), @selector(instance),
        @selector(sharedManager), @selector(singleton), @selector(defaultInstance),
        @selector(sharedMenu), @selector(menu), @selector(manager)
    };
    int numSels = sizeof(singletonSels) / sizeof(singletonSels[0]);

    /* Show selectors to try */
    SEL showSels[] = {
        @selector(show), @selector(showMenu), @selector(activate),
        @selector(enable), @selector(start), @selector(setup),
        @selector(showButton), @selector(showFloatingButton),
        @selector(createMenu), @selector(initMenu), @selector(loadMenu)
    };
    int numShowSels = sizeof(showSels) / sizeof(showSels[0]);

    int found = 0;

    for (unsigned int i = 0; i < classCount; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        const char *name = class_getName(cls);
        if (!name || !bp_isNonSystemClass(name)) continue;

        /* Phải là menu-related class HOẶC có auth-related methods */
        BOOL isMenu = bp_isMenuClassName(name);
        if (!isMenu) {
            /* Kiểm tra xem class có auth-related methods không */
            @try {
                unsigned int mc = 0;
                Method *methods = class_copyMethodList(cls, &mc);
                if (methods) {
                    for (unsigned int j = 0; j < mc && !isMenu; j++) {
                        const char *sn = sel_getName(method_getName(methods[j]));
                        if (sn && bp_isVerifySelector(sn)) isMenu = YES;
                    }
                    free(methods);
                }
            } @catch (NSException *e) {}
        }
        if (!isMenu) continue;

        /* Tìm singleton instance */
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

        BPLOG("KeyBypass MENU: Found singleton [%s]", name);
        found++;

        /* Set auth properties → YES */
        for (NSString *prop in authProps) {
            @try {
                [instance setValue:@YES forKey:prop];
                BPLOG("KeyBypass MENU: Set %s.%{public}s = YES", name, [prop UTF8String]);
            } @catch (NSException *e) {
                /* Property doesn't exist → ignore */
            }
        }

        /* Gọi show/activate methods */
        for (int s = 0; s < numShowSels; s++) {
            if ([instance respondsToSelector:showSels[s]]) {
                @try {
                    ((void(*)(id, SEL))objc_msgSend)(instance, showSels[s]);
                    BPLOG("KeyBypass MENU: Called [%s %s]", name, sel_getName(showSels[s]));
                } @catch (NSException *e) {}
            }
        }

        /* Nếu là UIView → force unhide */
        if ([instance isKindOfClass:[UIView class]]) {
            UIView *v = (UIView *)instance;
            dispatch_async(dispatch_get_main_queue(), ^{
                v.hidden = NO;
                v.alpha = 1.0f;
                v.userInteractionEnabled = YES;
                BPLOG("KeyBypass MENU: Unhid view [%s]", name);
            });
        }
    }

    free(classes);
    BPLOG("KeyBypass MENU: Found %d menu singletons", found);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   activateHiddenMenus — Main Entry
#pragma mark - ═══════════════════════════════════════

void activateHiddenMenus() {
    BPLOG("KeyBypass: Activating hidden menus...");

    /* Lần 1: ngay lập tức */
    dispatch_async(dispatch_get_main_queue(), ^{
        @autoreleasepool {
            for (UIWindow *w in getAllWindows()) recursivelyUnhideMenuViews(w);
            patchMenuSingletons();
        }
    });

    /* Lần 2: sau 3 giây (menu có thể chưa tạo xong) */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3*NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        @autoreleasepool {
            for (UIWindow *w in getAllWindows()) recursivelyUnhideMenuViews(w);
            patchMenuSingletons();
        }
    });

    /* Lần 3: sau 8 giây */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8*NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        @autoreleasepool {
            for (UIWindow *w in getAllWindows()) recursivelyUnhideMenuViews(w);
            patchMenuSingletons();
        }
    });

    /* Lần 4: sau 15 giây (đợi game load hoàn toàn) */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 15*NSEC_PER_SEC),
                   dispatch_get_main_queue(), ^{
        @autoreleasepool {
            for (UIWindow *w in getAllWindows()) recursivelyUnhideMenuViews(w);
            patchMenuSingletons();
        }
    });
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   UI Scanners (Early + Full)
#pragma mark - ═══════════════════════════════════════

static int g_scanCount = 0;

static void uiScanTick(void) {
    g_scanCount++;
    @autoreleasepool {
        @try {
            NSArray<UIWindow*> *windows = getAllWindows();

            for (UIWindow *window in windows) {
                /* Xoá blocking key views */
                for (UIView *view in [window.subviews reverseObjectEnumerator]) {
                    if (isBlockingKeyView(view)) {
                        BPLOG("KeyBypass UI: Removing key view");
                        view.hidden = YES;
                        [view removeFromSuperview];
                    }
                }

                /* Dismiss presented key alerts/VCs */
                UIViewController *rootVC = window.rootViewController;
                if (!rootVC) continue;
                UIViewController *presented = rootVC.presentedViewController;
                while (presented) {
                    UIViewController *next = presented.presentedViewController;
                    if ([presented isKindOfClass:[UIAlertController class]]) {
                        UIAlertController *alert = (UIAlertController *)presented;
                        if (bp_matchesKeyPattern(alert.title) || bp_matchesKeyPattern(alert.message)) {
                            [presented dismissViewControllerAnimated:NO completion:nil];
                            break;
                        }
                        if (alert.textFields.count > 0) {
                            for (UITextField *f in alert.textFields) {
                                if (bp_matchesKeyPattern(f.placeholder)) {
                                    [presented dismissViewControllerAnimated:NO completion:nil];
                                    break;
                                }
                            }
                        }
                    } else if (isBlockingKeyView(presented.view)) {
                        [presented dismissViewControllerAnimated:NO completion:nil];
                        break;
                    }
                    presented = next;
                }
            }

            /* Cũng unhide menu views mỗi lần scan */
            if (g_scanCount % 10 == 0) {
                for (UIWindow *w in windows) recursivelyUnhideMenuViews(w);
            }

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            UIWindow *keyWin = [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
            for (UIWindow *window in windows) {
                if (window == keyWin) continue;
                if (isBlockingKeyView(window)) window.hidden = YES;
            }
        } @catch (NSException *e) {}
    }
}

/*
 * Early scanner — bắt đầu 1s sau constructor.
 * Chạy trên main thread qua dispatch_after.
 * Mục tiêu: bắt key views TRƯỚC KHI mod menu kịp hiện.
 */
void startEarlyScanner() {
    for (int delay = 1; delay <= 5; delay++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            @autoreleasepool {
                @try {
                    NSArray<UIWindow*> *windows = getAllWindows();
                    for (UIWindow *w in windows) {
                        for (UIView *v in [w.subviews reverseObjectEnumerator]) {
                            if (isBlockingKeyView(v)) {
                                BPLOG("KeyBypass EARLY: Removing key view at %ds", delay);
                                v.hidden = YES;
                                [v removeFromSuperview];
                            }
                        }
                        /* Cũng thử unhide menu views sớm */
                        recursivelyUnhideMenuViews(w);
                    }
                } @catch (NSException *e) {}
            }
        });
    }
    BPLOG("KeyBypass: Early scanner scheduled (1-5s)");
}

/*
 * Full scanner — bắt đầu sau khi Phase 2 init xong.
 * 0.5s interval × 60 lần, rồi 3s interval × 40 lần.
 */
void startUIScanner() {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            g_scanCount = 0;
            NSTimer *fast = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                           repeats:YES
                                                             block:^(NSTimer *t) {
                uiScanTick();
                if (g_scanCount >= 60) {
                    [t invalidate];
                    [NSTimer scheduledTimerWithTimeInterval:3.0 repeats:YES
                                                     block:^(NSTimer *st) {
                        uiScanTick();
                        if (g_scanCount >= 100) {
                            [st invalidate];
                            BPLOG("KeyBypass: Scanner done (%d scans)", g_scanCount);
                        }
                    }];
                }
            }];
            [[NSRunLoop mainRunLoop] addTimer:fast forMode:NSRunLoopCommonModes];
        } @catch (NSException *e) {}
    });
}

} /* namespace KeyBypass */
