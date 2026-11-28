/*
 * esp_overlay.mm — ESP Locator
 * Vẽ hộp ESP bằng Core Graphics trên transparent UIWindow.
 * Dùng CADisplayLink để cập nhật mỗi frame.
 *
 * CHỈ vẽ hình vuông / chữ nhật quanh nhân vật + khoảng cách.
 * Không aim, không crosshair, không chức năng khác.
 */

#import "esp_overlay.h"
#import "esp_engine.h"

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <os/log.h>

static os_log_t oLog() {
    static os_log_t l = os_log_create("com.esp.locator", "Overlay");
    return l;
}

/* ══════════════════════════════════════════════════════════════ */
/*  ESPView — custom UIView vẽ ESP boxes                        */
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
        self.userInteractionEnabled = NO; /* Không chặn touch game */
        self.clearsContextBeforeDrawing = YES;
    }
    return self;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    const auto& entities = ESPEngine::getEntities();
    if (entities.empty()) return;

    ESPConfig cfg = self.config;

    /* Màu hộp */
    CGColorRef boxColor = [UIColor colorWithRed:cfg.boxColorR
                                          green:cfg.boxColorG
                                           blue:cfg.boxColorB
                                          alpha:cfg.boxColorA].CGColor;

    /* Màu text */
    UIColor* textColor = [UIColor colorWithRed:1.0f green:1.0f blue:1.0f alpha:0.9f];
    UIFont*  font      = [UIFont boldSystemFontOfSize:cfg.fontSize];
    NSDictionary* textAttrs = @{
        NSFontAttributeName            : font,
        NSForegroundColorAttributeName : textColor,
    };

    /* Shadow cho text dễ đọc */
    NSShadow* shadow = [[NSShadow alloc] init];
    shadow.shadowColor  = [UIColor blackColor];
    shadow.shadowOffset = CGSizeMake(1, 1);
    shadow.shadowBlurRadius = 2;
    NSMutableDictionary* shadowAttrs = [textAttrs mutableCopy];
    shadowAttrs[NSShadowAttributeName] = shadow;

    float screenW = rect.size.width;
    float screenH = rect.size.height;

    for (const auto& e : entities) {
        /* ── Vẽ hộp ESP ──────────────────────────────────────── */
        CGRect box = CGRectMake(e.screenX, e.screenY, e.boxWidth, e.boxHeight);

        /* Kiểm tra hộp có nằm trong màn hình không (ít nhất 1 phần) */
        if (box.origin.x + box.size.width < 0 || box.origin.x > screenW) continue;
        if (box.origin.y + box.size.height < 0 || box.origin.y > screenH) continue;

        CGContextSetStrokeColorWithColor(ctx, boxColor);
        CGContextSetLineWidth(ctx, cfg.lineWidth);
        CGContextStrokeRect(ctx, box);

        /* ── Vẽ snapline (đường nối từ chân màn hình) ─────── */
        if (cfg.snaplineWidth > 0) {
            CGContextSetLineWidth(ctx, cfg.snaplineWidth);
            CGContextSetStrokeColorWithColor(ctx, boxColor);
            CGContextMoveToPoint(ctx, screenW / 2.0f, screenH);
            CGContextAddLineToPoint(ctx,
                e.screenX + e.boxWidth / 2.0f,
                e.screenY + e.boxHeight);
            CGContextStrokePath(ctx);
        }

        /* ── Vẽ khoảng cách ──────────────────────────────────── */
        if (cfg.showDistance) {
            NSString* distText = [NSString stringWithFormat:@"%.0fm", e.distance];
            CGPoint textPos = CGPointMake(
                e.screenX + (e.boxWidth - 40) / 2.0f,
                e.screenY + e.boxHeight + 2.0f);
            [distText drawAtPoint:textPos withAttributes:shadowAttrs];
        }

        /* ── Vẽ tên ──────────────────────────────────────────── */
        if (cfg.showName && e.name[0] != 0) {
            NSString* nameText = @(e.name);
            CGPoint namePos = CGPointMake(
                e.screenX,
                e.screenY - cfg.fontSize - 4.0f);
            [nameText drawAtPoint:namePos withAttributes:shadowAttrs];
        }
    }
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  ESPOverlayController — quản lý window + display link        */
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
    self.config  = config;
    self.enabled = YES;

    dispatch_async(dispatch_get_main_queue(), ^{
        [self createOverlay];
        [self startDisplayLink];
    });
}

- (void)createOverlay {
    /* Window trên cùng, trong suốt */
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

    self.espView = [[ESPView alloc] initWithFrame:UIScreen.mainScreen.bounds
                                           config:self.config];
    self.espView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                    UIViewAutoresizingFlexibleHeight;
    [self.overlayWindow.rootViewController.view addSubview:self.espView];

    os_log_info(oLog(), "Overlay window created (%.0fx%.0f)",
                UIScreen.mainScreen.bounds.size.width,
                UIScreen.mainScreen.bounds.size.height);
}

- (void)startDisplayLink {
    self.displayLink = [CADisplayLink displayLinkWithTarget:self
                                                  selector:@selector(onFrame:)];
    self.displayLink.preferredFramesPerSecond = 60;
    [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop]
                           forMode:NSRunLoopCommonModes];
    os_log_info(oLog(), "Display link started (60 fps)");
}

- (void)onFrame:(CADisplayLink*)link {
    if (!self.enabled) return;

    @autoreleasepool {
        /* Quét entity mới nếu đủ interval */
        if (ESPEngine::needsRescan()) {
            ESPEngine::scanEntities();
        }

        /* Cập nhật toạ độ màn hình mỗi frame */
        ESPEngine::updateScreenPositions();

        /* Vẽ lại */
        [self.espView setNeedsDisplay];
    }
}

- (void)setOverlayEnabled:(BOOL)enabled {
    self.enabled = enabled;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.overlayWindow.hidden = !enabled;
    });
}

- (void)updateConfig:(ESPConfig)config {
    self.config = config;
    self.espView.config = config;
}

- (void)shutdown {
    [self.displayLink invalidate];
    self.displayLink = nil;
    self.overlayWindow.hidden = YES;
    self.overlayWindow = nil;
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  C++ namespace wrapper                                        */
/* ══════════════════════════════════════════════════════════════ */

static ESPOverlayController* g_controller = nil;

namespace ESPOverlay {

void initialize(const ESPConfig& config) {
    if (g_controller) return;
    g_controller = [[ESPOverlayController alloc] init];
    [g_controller setupWithConfig:config];
    os_log_info(oLog(), "ESP overlay initialized");
}

void updateConfig(const ESPConfig& config) {
    if (g_controller) [g_controller updateConfig:config];
}

void setEnabled(bool enabled) {
    if (g_controller) [g_controller setOverlayEnabled:enabled];
}

bool isEnabled() {
    return g_controller ? g_controller.enabled : false;
}

void shutdown() {
    if (g_controller) {
        [g_controller shutdown];
        g_controller = nil;
    }
}

} /* namespace ESPOverlay */
