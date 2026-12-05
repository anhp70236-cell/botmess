// overlay.mm - v1.1.0: cua so trong suot + ve ESP
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

#include <vector>

#include "overlay.h"
#include "esp.h"
#include "config.h"
#include "menu.h"
#include "stealth.h"
#include "mwre/log.h"

@interface MWRefresher : NSObject
+ (instancetype)shared;
- (void)tick:(CADisplayLink *)l;
@end

// ---------------------------------------------------------------- draw view
@interface MWOverlayView : UIView
@end

@implementation MWOverlayView
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}
- (BOOL)canBecomeFirstResponder { return NO; }

static UIColor *C4(float r, float g, float b, float a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    Settings &S = Config::Get();
    if (!S.master) return;

    std::vector<Esp::Ent> list = Esp::Snapshot();
    if (list.empty()) return;

    const CGSize sz = self.bounds.size;
    const CGFloat sx = sz.width / (CGFloat)(Esp::ViewW() > 0 ? Esp::ViewW() : 1);
    const CGFloat sy = sz.height / (CGFloat)(Esp::ViewH() > 0 ? Esp::ViewH() : 1);
    if (sx <= 0 || sy <= 0) return;

    UIFont *font = [UIFont monospacedSystemFontOfSize:S.fontSize weight:UIFontWeightSemibold];
    UIFont *small = [UIFont monospacedSystemFontOfSize:MAX(8.f, S.fontSize - 2.f)
                                                weight:UIFontWeightBold];

    CGContextSetShouldAntialias(ctx, true);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    for (const auto &e : list) {
        UIColor *c;
        if (e.isSelf)           c = C4(0.30f, 0.85f, 1.00f, 0.95f);
        else if (e.sameTeam)  c = C4(0.35f, 0.95f, 0.50f, 0.95f);
        else if (e.bot)       c = C4(0.72f, 0.72f, 0.78f, 0.90f);
        else                  c = C4(1.00f, 0.23f, 0.33f, 0.95f);

        CGFloat fx = e.feet.x * sx;
        CGFloat fy = e.feet.y * sy;
        CGFloat hx = e.head.x * sx;
        CGFloat hy = e.head.y * sy;

        CGFloat bh = fy - hy;
        if (bh < 10) continue;
        CGFloat bw = bh * 0.45f;
        if (bw < 8) bw = 8;
        CGFloat bx = fx - bw / 2;

        if (S.box) {
            if (S.outlined) {
                CGContextSetStrokeColorWithColor(ctx, C4(0, 0, 0, 0.55).CGColor);
                CGContextSetLineWidth(ctx, S.thick + 2.0f);
                CGContextStrokeRect(ctx, CGRectMake(bx, hy, bw, bh));
            }
            CGContextSetStrokeColorWithColor(ctx, c.CGColor);
            CGContextSetLineWidth(ctx, S.thick);
            CGContextStrokeRect(ctx, CGRectMake(bx, hy, bw, bh));

            // 4 goc dam hon cho de nhin
            CGFloat k = MIN(bw, bh) * 0.22f;
            CGContextSetLineWidth(ctx, S.thick + 0.8f);
            CGContextMoveToPoint(ctx, bx, hy + k); CGContextAddLineToPoint(ctx, bx, hy);
            CGContextAddLineToPoint(ctx, bx + k, hy);
            CGContextMoveToPoint(ctx, bx + bw - k, hy); CGContextAddLineToPoint(ctx, bx + bw, hy);
            CGContextAddLineToPoint(ctx, bx + bw, hy + k);
            CGContextMoveToPoint(ctx, bx, hy + bh - k); CGContextAddLineToPoint(ctx, bx, hy + bh);
            CGContextAddLineToPoint(ctx, bx + k, hy + bh);
            CGContextMoveToPoint(ctx, bx + bw - k, hy + bh); CGContextAddLineToPoint(ctx, bx + bw, hy + bh);
            CGContextAddLineToPoint(ctx, bx + bw, hy + bh - k);
            CGContextStrokePath(ctx);
        }

        if (S.line) {
            CGContextSetStrokeColorWithColor(ctx, [c colorWithAlphaComponent:0.35f].CGColor);
            CGContextSetLineWidth(ctx, 1.0);
            CGContextMoveToPoint(ctx, sz.width / 2, sz.height - 2);
            CGContextAddLineToPoint(ctx, fx, fy);
            CGContextStrokePath(ctx);
        }

        if (S.hp && e.hp >= 0 && e.maxHp > 0) {
            CGFloat p = e.hp / e.maxHp;
            if (p < 0) p = 0;
            if (p > 1) p = 1;
            CGFloat hpx = bx - 5;
            CGFloat hph = bh;
            CGContextSetFillColorWithColor(ctx, C4(0, 0, 0, 0.55).CGColor);
            CGContextFillRect(ctx, CGRectMake(hpx - 1, hy - 1, 4.5f, hph + 2));
            UIColor *hc = p > 0.5 ? C4(0.30f, 0.95f, 0.45f, 1) : (p > 0.22 ? C4(1, 0.80f, 0.20f, 1) : C4(1, 0.25f, 0.30f, 1));
            CGContextSetFillColorWithColor(ctx, hc.CGColor);
            CGContextFillRect(ctx, CGRectMake(hpx, hy + hph * (1 - p), 2.5f, hph * p));
        }

        NSString *label = nil;
        if (S.name) label = [NSString stringWithUTF8String:e.name.c_str()];
        if (label.length) {
            NSMutableString *ms = [label mutableCopy];
            if (e.bot) [ms appendString:@"  [BOT]"];
            if (S.dist) [ms appendFormat:@"  %.0fm", e.dist];
            NSDictionary *attrs = @{
                NSFontAttributeName: font,
                NSForegroundColorAttributeName: c,
                NSStrokeColorAttributeName: UIColor.blackColor,
                NSStrokeWidthAttributeName: S.outlined ? @(-3.5) : @(0),
            };
            CGSize ts = [ms sizeWithAttributes:attrs];
            [ms drawAtPoint:CGPointMake(fx - ts.width / 2, hy - ts.height - 3) withAttributes:attrs];
        }
    }
}
@end

// ---------------------------------------------------------------- window
@interface MWContainer : UIView
@end

@implementation MWContainer
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == self) return nil;      // cho touch xuyen xuong game
    return v;
}
@end

@interface MWWindow : UIWindow
@end

@implementation MWWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *v = [super hitTest:point withEvent:event];
    if (v == self || v == self.rootViewController.view) return nil;
    return v;
}
- (BOOL)canBecomeKeyWindow { return NO; }
@end

// ---------------------------------------------------------------- state
static MWWindow *g_win = nil;
static MWContainer *g_container = nil;
static MWOverlayView *g_draw = nil;
static BOOL g_interactive = NO;
static BOOL g_hidden = NO;

namespace Overlay {

static UIWindowScene *findScene() {
    UIWindowScene *fallback = nil;
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *ws = (UIWindowScene *)s;
        if (!fallback) fallback = ws;
        if (ws.activationState == UISceneActivationStateForegroundActive) return ws;
    }
    return fallback;
}

void Start() {
    if (g_win) { g_win.hidden = g_hidden; return; }
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ Start(); });
        return;
    }

    UIWindowScene *scene = findScene();
    if (!scene) return;

    CGRect frame = scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(frame)) frame = UIScreen.mainScreen.bounds;

    g_win = [[MWWindow alloc] initWithWindowScene:scene];
    g_win.frame = frame;
    g_win.windowLevel = UIWindowLevelAlert + 2;
    g_win.backgroundColor = UIColor.clearColor;
    g_win.opaque = NO;
    g_win.hidden = NO;
    g_win.rootViewController = [UIViewController new];
    g_win.rootViewController.view.backgroundColor = UIColor.clearColor;

    g_container = [[MWContainer alloc] initWithFrame:g_win.bounds];
    g_container.backgroundColor = UIColor.clearColor;
    g_container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [g_win.rootViewController.view addSubview:g_container];

    g_draw = [[MWOverlayView alloc] initWithFrame:g_container.bounds];
    g_draw.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [g_container addSubview:g_draw];

    Menu::Install(g_container);
    Stealth::InstallPanic(g_container);

    mwlog("overlay:start frame=%.0fx%.0f", frame.size.width, frame.size.height);

    if (Config::Get().screenShield) Stealth::ApplyScreenShield(true);

    // ve lai 60fps (chi khi co du lieu)
    CADisplayLink *link = [CADisplayLink displayLinkWithTarget:[MWRefresher shared]
                                                      selector:@selector(tick:)];
    [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

void Stop() {
    g_win.hidden = YES;
    g_win = nil;
    g_container = nil;
    g_draw = nil;
}

UIView *RootView() { return g_container; }

void SetInteractive(bool on) { g_interactive = on; }

void SetHidden(bool h) {
    g_hidden = h;
    g_win.hidden = h;
}

bool IsRunning() { return g_win != nil; }

void Redraw() {
    [g_draw setNeedsDisplay];
}

}  // namespace Overlay

// ---------------------------------------------------------------- refresher
@implementation MWRefresher
+ (instancetype)shared {
    static MWRefresher *s = nil;
    if (!s) s = [MWRefresher new];
    return s;
}
- (void)tick:(CADisplayLink *)l {
    if (g_hidden || !g_draw) return;
    if (!Config::Get().master) return;
    [g_draw setNeedsDisplay];
}
@end
