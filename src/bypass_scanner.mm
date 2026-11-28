/*
 * bypass_scanner.mm — KeyBypass v2.1 (Fixed)
 * ═══════════════════════════════════════════════════
 * Runtime class scanner + UI view hierarchy scanner.
 *
 * v2.1: Thêm patterns "invalid auth response", "auth failed" v.v.
 *       vào UI scanner để catch error messages.
 */

#import "bypass.h"
#import <cstring>

#pragma mark - ═══════════════════════════════════════
#pragma mark   Runtime Class Scanner
#pragma mark - ═══════════════════════════════════════

static BOOL bp_hook_return_yes(id self, SEL _cmd) {
    return YES;
}

static void bp_hook_return_void(id self, SEL _cmd) {
    BPLOG("KeyBypass RT: Blocked [%s %s]",
          class_getName([self class]), sel_getName(_cmd));
}

namespace KeyBypass {

void scanAndPatchRuntime() {
    BPLOG("KeyBypass: Starting runtime scan...");
    int patchedCount = 0;
    unsigned int classCount = 0;

    @try {
        Class *classes = objc_copyClassList(&classCount);
        if (!classes) return;

        for (unsigned int i = 0; i < classCount; i++) {
            Class cls = classes[i];
            if (!cls) continue;
            const char *name = class_getName(cls);
            if (!name) continue;

            /* Skip framework/system classes */
            if (name[0] == '_')                continue;
            if (strncmp(name, "NS",  2) == 0)  continue;
            if (strncmp(name, "UI",  2) == 0)  continue;
            if (strncmp(name, "CA",  2) == 0)  continue;
            if (strncmp(name, "CF",  2) == 0)  continue;
            if (strncmp(name, "CG",  2) == 0)  continue;
            if (strncmp(name, "CI",  2) == 0)  continue;
            if (strncmp(name, "AV",  2) == 0)  continue;
            if (strncmp(name, "SK",  2) == 0)  continue;
            if (strncmp(name, "MK",  2) == 0)  continue;
            if (strncmp(name, "CL",  2) == 0)  continue;
            if (strncmp(name, "WK",  2) == 0)  continue;
            if (strncmp(name, "GK",  2) == 0)  continue;
            if (strncmp(name, "SC",  2) == 0)  continue;
            if (strncmp(name, "PK",  2) == 0)  continue;
            if (strncmp(name, "MT",  2) == 0)  continue;
            if (strncmp(name, "OS_", 3) == 0)  continue;
            if (strncmp(name, "GC",  2) == 0)  continue;
            if (strncmp(name, "AF",  2) == 0)  continue;
            if (strncmp(name, "BP",  2) == 0)  continue;
            if (strstr(name, "KeyBypass"))      continue;

            @try {
                unsigned int methodCount = 0;
                Method *methods = class_copyMethodList(cls, &methodCount);
                if (!methods) continue;

                for (unsigned int j = 0; j < methodCount; j++) {
                    SEL sel = method_getName(methods[j]);
                    const char *selName = sel_getName(sel);
                    if (!selName || !bp_isVerifySelector(selName)) continue;

                    char retType[8] = {0};
                    method_getReturnType(methods[j], retType, sizeof(retType));

                    if (retType[0] == 'B' || retType[0] == 'c' ||
                        retType[0] == 'i' || retType[0] == 'q') {
                        method_setImplementation(methods[j],
                                                 (IMP)bp_hook_return_yes);
                        patchedCount++;
                        BPLOG("KeyBypass RT: [%s %s] → YES", name, selName);
                    } else if (retType[0] == 'v') {
                        NSString *sn = [NSString stringWithUTF8String:selName];
                        NSString *sl = [sn lowercaseString];
                        if ([sl containsString:@"show"]    ||
                            [sl containsString:@"present"] ||
                            [sl containsString:@"require"] ||
                            [sl containsString:@"display"] ||
                            [sl containsString:@"prompt"]  ||
                            [sl containsString:@"alert"]) {
                            method_setImplementation(methods[j],
                                                     (IMP)bp_hook_return_void);
                            patchedCount++;
                            BPLOG("KeyBypass RT: Blocked [%s %s]", name, selName);
                        }
                    }
                }
                free(methods);
            } @catch (NSException *e) { continue; }
        }
        free(classes);
    } @catch (NSException *e) {
        BPERR("KeyBypass: Runtime scan exception");
    }

    BPLOG("KeyBypass: Runtime scan done — %d methods patched", patchedCount);
}

#pragma mark - ═══════════════════════════════════════
#pragma mark   UI View Hierarchy Scanner
#pragma mark - ═══════════════════════════════════════

static int g_scanCount = 0;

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
            UIView *current = stack.lastObject;
            [stack removeLastObject];

            if ([current isKindOfClass:[UITextField class]]) {
                hasTextField = YES;
                UITextField *tf = (UITextField *)current;
                if (bp_matchesKeyPattern(tf.placeholder) ||
                    bp_matchesKeyPattern(tf.text)) {
                    hasKeyText = YES;
                }
            }
            if ([current isKindOfClass:[UILabel class]]) {
                UILabel *label = (UILabel *)current;
                if (bp_matchesKeyPattern(label.text)) {
                    hasKeyText = YES;
                }
            }
            if ([current isKindOfClass:[UIButton class]]) {
                UIButton *btn = (UIButton *)current;
                if (bp_matchesKeyPattern(btn.currentTitle)) {
                    hasKeyText = YES;
                }
            }
            if ([current isKindOfClass:[UITextView class]]) {
                UITextView *tv = (UITextView *)current;
                if (bp_matchesKeyPattern(tv.text)) {
                    hasKeyText = YES;
                }
            }

            for (UIView *sub in current.subviews) {
                [stack addObject:sub];
            }
        }

        if (hasTextField && hasKeyText) return YES;
        if (hasKeyText && viewArea > screenArea * 0.7) return YES;
    } @catch (NSException *e) { /* ignore */ }

    return NO;
}

static NSArray<UIWindow*>* getAllWindows(void) {
    NSMutableArray<UIWindow*> *all = [NSMutableArray array];
    @try {
        if (@available(iOS 15.0, *)) {
            for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
                if ([scene isKindOfClass:[UIWindowScene class]]) {
                    [all addObjectsFromArray:((UIWindowScene *)scene).windows];
                }
            }
        }
        if (all.count == 0) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            [all addObjectsFromArray:[UIApplication sharedApplication].windows];
#pragma clang diagnostic pop
        }
    } @catch (NSException *e) { /* ignore */ }
    return all;
}

static void uiScanTick(void) {
    g_scanCount++;

    @autoreleasepool {
        @try {
            NSArray<UIWindow*> *windows = getAllWindows();

            for (UIWindow *window in windows) {
                for (UIView *view in [window.subviews reverseObjectEnumerator]) {
                    if (isBlockingKeyView(view)) {
                        BPLOG("KeyBypass UI: Removing blocking view [%{public}s]",
                              [NSStringFromClass([view class]) UTF8String]);
                        view.hidden = YES;
                        [view removeFromSuperview];
                    }
                }

                UIViewController *rootVC = window.rootViewController;
                if (!rootVC) continue;

                UIViewController *presented = rootVC.presentedViewController;
                while (presented) {
                    UIViewController *next = presented.presentedViewController;

                    if ([presented isKindOfClass:[UIAlertController class]]) {
                        UIAlertController *alert = (UIAlertController *)presented;
                        BOOL isKeyVC = NO;
                        if (bp_matchesKeyPattern(alert.title) ||
                            bp_matchesKeyPattern(alert.message)) {
                            isKeyVC = YES;
                        }
                        if (!isKeyVC && alert.textFields.count > 0) {
                            for (UITextField *f in alert.textFields) {
                                if (bp_matchesKeyPattern(f.placeholder)) {
                                    isKeyVC = YES;
                                    break;
                                }
                            }
                        }
                        if (isKeyVC) {
                            BPLOG("KeyBypass UI: Dismissing alert — \"%{public}s\"",
                                  [alert.title UTF8String] ?: "");
                            [presented dismissViewControllerAnimated:NO
                                                          completion:nil];
                            break;
                        }
                    } else if (isBlockingKeyView(presented.view)) {
                        BPLOG("KeyBypass UI: Dismissing blocking VC");
                        [presented dismissViewControllerAnimated:NO
                                                      completion:nil];
                        break;
                    }

                    presented = next;
                }
            }

            /* Check extra windows */
            UIWindow *keyWin = nil;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            keyWin = [UIApplication sharedApplication].keyWindow;
#pragma clang diagnostic pop
            for (UIWindow *window in windows) {
                if (window == keyWin) continue;
                if (isBlockingKeyView(window)) {
                    BPLOG("KeyBypass UI: Hiding blocking window");
                    window.hidden = YES;
                }
            }
        } @catch (NSException *e) { /* ignore */ }
    }
}

void startUIScanner() {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            g_scanCount = 0;

            NSTimer *fastTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                                repeats:YES
                                                                  block:^(NSTimer *timer) {
                uiScanTick();
                if (g_scanCount >= 60) {
                    [timer invalidate];
                    BPLOG("KeyBypass UI: Fast scan done → slow scan");
                    [NSTimer scheduledTimerWithTimeInterval:3.0
                                                   repeats:YES
                                                     block:^(NSTimer *slowTimer) {
                        uiScanTick();
                        if (g_scanCount >= 100) {
                            [slowTimer invalidate];
                            BPLOG("KeyBypass UI: Scanner done (%d scans)", g_scanCount);
                        }
                    }];
                }
            }];
            [[NSRunLoop mainRunLoop] addTimer:fastTimer
                                     forMode:NSRunLoopCommonModes];
        } @catch (NSException *e) {
            BPERR("KeyBypass: UI scanner start failed");
        }
    });
}

} /* namespace KeyBypass */
