/*
 * esp_overlay.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════════
 * Vẽ hộp ESP bằng Core Graphics trên transparent overlay.
 * Anti-crash: mọi UIKit call đều check app ready + @try/@catch.
 * CHỈ ESP — KHÔNG aim, KHÔNG crosshair, KHÔNG chức năng khác.
 */

#import "esp_overlay.h"
#import "esp_engine.h"
#import "esp_menu.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <os/log.h>

static os_log_t oLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Overlay");
    return l;
}

/* ══════════════════════════════════════════════════════════════ */
/*  ESPView                                                      */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPView : UIView
@property (nonatomic) ESPConfig config;
@end

@implementation ESPView

- (instancetype)initWithFrame:(CGRect)frame config:(ESPConfig)config {
    self = [super initWithFrame:frame];
    if (self) {
        self.config = config;
        self.opaque = NO;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.clearsContextBeforeDrawing = YES;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    @try {
        CGContextRef ctx = UIGraphicsGetCurrentContext();
        if (!ctx) return;

        const auto& entities = ESPEngine::getEntities();
        if (entities.empty()) return;

        ESPConfig cfg = self.config;
        float screenW = rect.size.width;
        float screenH = rect.size.height;

        UIColor* boxUIColor = [UIColor colorWithRed:cfg.boxColorR green:cfg.boxColorG
                                               blue:cfg.boxColorB alpha:cfg.boxColorA];
        CGColorRef boxColor = boxUIColor.CGColor;

        UIFont*  font = [UIFont monospacedSystemFontOfSize:cfg.fontSize weight:UIFontWeightBold];

        NSShadow* shadow = [[NSShadow alloc] init];
        shadow.shadowColor = [UIColor colorWithWhite:0 alpha:0.8];
        shadow.shadowOffset = CGSizeMake(1, 1);
        shadow.shadowBlurRadius = 2;

        NSDictionary* textAttrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: [UIColor whiteColor],
            NSShadowAttributeName: shadow,
        };

        for (const auto& e : entities) {
            CGRect box = CGRectMake(e.screenX, e.screenY, e.boxWidth, e.boxHeight);

            /* Kiểm tra trong màn hình */
            if (box.origin.x + box.size.width < -50 || box.origin.x > screenW + 50) continue;
            if (box.origin.y + box.size.height < -50 || box.origin.y > screenH + 50) continue;

            /* ── Màu theo khoảng cách ─────────────────────────── */
            CGColorRef drawColor = boxColor;
            if (e.distance < 30.0f) {
                drawColor = [UIColor colorWithRed:1.0 green:0.2 blue:0.2 alpha:cfg.boxColorA].CGColor;
            } else if (e.distance < 80.0f) {
                drawColor = [UIColor colorWithRed:1.0 green:0.8 blue:0.0 alpha:cfg.boxColorA].CGColor;
            }

            /* ── Vẽ hộp chính ─────────────────────────────────── */
            CGContextSetStrokeColorWithColor(ctx, drawColor);
            CGContextSetLineWidth(ctx, cfg.lineWidth);
            CGContextStrokeRect(ctx, box);

            /* ── Corner highlights (4 góc) ─────────────────────── */
            float cornerLen = fminf(box.size.width, box.size.height) * 0.25f;
            CGContextSetLineWidth(ctx, cfg.lineWidth + 1);
            CGContextSetStrokeColorWithColor(ctx, [UIColor whiteColor].CGColor);

            /* Top-left */
            CGContextMoveToPoint(ctx, box.origin.x, box.origin.y + cornerLen);
            CGContextAddLineToPoint(ctx, box.origin.x, box.origin.y);
            CGContextAddLineToPoint(ctx, box.origin.x + cornerLen, box.origin.y);
            CGContextStrokePath(ctx);

            /* Top-right */
            float r = box.origin.x + box.size.width;
            CGContextMoveToPoint(ctx, r - cornerLen, box.origin.y);
            CGContextAddLineToPoint(ctx, r, box.origin.y);
            CGContextAddLineToPoint(ctx, r, box.origin.y + cornerLen);
            CGContextStrokePath(ctx);

            /* Bottom-left */
            float b = box.origin.y + box.size.height;
            CGContextMoveToPoint(ctx, box.origin.x, b - cornerLen);
            CGContextAddLineToPoint(ctx, box.origin.x, b);
            CGContextAddLineToPoint(ctx, box.origin.x + cornerLen, b);
            CGContextStrokePath(ctx);

            /* Bottom-right */
            CGContextMoveToPoint(ctx, r - cornerLen, b);
            CGContextAddLineToPoint(ctx, r, b);
            CGContextAddLineToPoint(ctx, r, b - cornerLen);
            CGContextStrokePath(ctx);

            /* ── Snapline ─────────────────────────────────────── */
            if (cfg.snaplineWidth > 0) {
                CGContextSetLineWidth(ctx, cfg.snaplineWidth);
                CGContextSetStrokeColorWithColor(ctx, drawColor);
                CGContextSetAlpha(ctx, 0.4f);
                CGContextMoveToPoint(ctx, screenW / 2.0f, screenH);
                CGContextAddLineToPoint(ctx,
                    e.screenX + e.boxWidth / 2.0f,
                    e.screenY + e.boxHeight);
                CGContextStrokePath(ctx);
                CGContextSetAlpha(ctx, 1.0f);
            }

            /* ── Khoảng cách ──────────────────────────────────── */
            if (cfg.showDistance) {
                NSString* distText = [NSString stringWithFormat:@"[%.0fm]", e.distance];
                CGSize textSize = [distText sizeWithAttributes:textAttrs];
                CGPoint textPos = CGPointMake(
                    e.screenX + (e.boxWidth - textSize.width) / 2.0f,
                    e.screenY + e.boxHeight + 2.0f);
                [distText drawAtPoint:textPos withAttributes:textAttrs];
            }

            /* ── Tên ──────────────────────────────────────────── */
            if (cfg.showName && e.name[0] != 0) {
                NSString* nameText = @(e.name);
                CGSize nameSize = [nameText sizeWithAttributes:textAttrs];
                CGPoint namePos = CGPointMake(
                    e.screenX + (e.boxWidth - nameSize.width) / 2.0f,
                    e.screenY - cfg.fontSize - 4.0f);
                [nameText drawAtPoint:namePos withAttributes:textAttrs];
            }
        }
    } @catch (NSException *e) {
        os_log_error(oLog(), "drawRect exception: %{public}s", [[e reason] UTF8String]);
    }
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  Overlay Controller                                           */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPOverlayController : NSObject
@property (nonatomic, strong) UIWindow*       overlayWindow;
@property (nonatomic, strong) ESPView*        espView;
@property (nonatomic, strong) CADisplayLink*  displayLink;
@property (nonatomic)         ESPConfig       config;
@property (nonatomic)         BOOL            enabled;
@end

@implementation ESPOverlayController

- (void)setupWithConfig:(ESPConfig)config {
    self.config = config;
    self.enabled = YES;

    if ([NSThread isMainThread]) {
        [self createOverlay];
        [self startDisplayLink];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self createOverlay];
            [self startDisplayLink];
        });
    }
}

- (void)createOverlay {
    @try {
        UIWindowScene* scene = nil;
        for (UIScene* s in UIApplication.sharedApplication.connectedScenes) {
            if (s.activationState == UISceneActivationStateForegroundActive &&
                [s isKindOfClass:[UIWindowScene class]]) {
                scene = (UIWindowScene*)s;
                break;
            }
        }

        if (scene) {
            self.overlayWindow = [[UIWindow alloc] initWithWindowScene:scene];
        } else {
            self.overlayWindow = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
        }

        self.overlayWindow.windowLevel = UIWindowLevelAlert + 100;
        self.overlayWindow.backgroundColor = [UIColor clearColor];
        self.overlayWindow.opaque = NO;
        self.overlayWindow.userInteractionEnabled = NO;
        self.overlayWindow.hidden = NO;
        self.overlayWindow.rootViewController = [[UIViewController alloc] init];
        self.overlayWindow.rootViewController.view.backgroundColor = [UIColor clearColor];
        self.overlayWindow.rootViewController.view.userInteractionEnabled = NO;

        self.espView = [[ESPView alloc] initWithFrame:UIScreen.mainScreen.bounds config:self.config];
        self.espView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.overlayWindow.rootViewController.view addSubview:self.espView];

        os_log_info(oLog(), "Overlay window created");
    } @catch (NSException *e) {
        os_log_error(oLog(), "createOverlay exception: %{public}s", [[e reason] UTF8String]);
    }
}

- (void)startDisplayLink {
    @try {
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(onFrame:)];
        self.displayLink.preferredFramesPerSecond = 60;
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    } @catch (NSException *e) {
        os_log_error(oLog(), "startDisplayLink exception");
    }
}

- (void)onFrame:(CADisplayLink*)link {
    if (!self.enabled) return;

    @autoreleasepool {
        @try {
            if (ESPEngine::needsRescan()) {
                ESPEngine::scanEntities();
            }
            ESPEngine::updateScreenPositions();

            self.espView.config = self.config;
            [self.espView setNeedsDisplay];

            ESPMenu::updateStats(ESPEngine::getEntityCount(), ESPEngine::getCurrentFPS());
        } @catch (NSException *e) {
            /* Ignore — sẽ thử lại frame sau */
        }
    }
}

- (void)shutdown {
    @try {
        [self.displayLink invalidate];
        self.displayLink = nil;
        self.overlayWindow.hidden = YES;
        self.overlayWindow = nil;
    } @catch (NSException *e) {
        /* Ignore */
    }
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  C++ wrapper                                                  */
/* ══════════════════════════════════════════════════════════════ */

static ESPOverlayController* g_controller = nil;

namespace ESPOverlay {

void initialize(const ESPConfig& config) {
    if (g_controller) return;
    @try {
        g_controller = [[ESPOverlayController alloc] init];
        [g_controller setupWithConfig:config];
    } @catch (NSException *e) {
        os_log_error(oLog(), "initialize exception");
        g_controller = nil;
    }
}

void updateConfig(const ESPConfig& config) {
    if (g_controller) g_controller.config = config;
}

void setEnabled(bool enabled) {
    if (g_controller) g_controller.enabled = enabled;
}

bool isEnabled() {
    return g_controller ? g_controller.enabled : false;
}

void shutdown() {
    @try {
        if (g_controller) {
            [g_controller shutdown];
            g_controller = nil;
        }
    } @catch (NSException *e) {
        g_controller = nil;
    }
}

} /* namespace ESPOverlay */
