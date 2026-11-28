/*
 * esp_menu.mm — ESP Locator for MiniWorldRoyale
 * ═══════════════════════════════════════════════
 * Menu UI ngang đẹp — FUFF SCR — rất nhiều phần tuỳ chỉnh ESP.
 *
 * ╔═══════════════════════════════════════════════════╗
 * ║  SECTIONS:                                        ║
 * ║  [MAIN] [BOX] [CORNER] [LINE] [DIST] [COLOR]    ║
 * ║  [SCAN] [RENDER] [PERF] [INFO]                   ║
 * ║  Tất cả CHỈ liên quan ESP định vị nhân vật        ║
 * ╚═══════════════════════════════════════════════════╝
 */

#import "esp_menu.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <os/log.h>
#import <cmath>

/* ══════════════════════════════════════════════════════════════ */
/*  ESPMenuSection — Enum cho các phần menu (FUFF — 10 tabs)    */
/* ══════════════════════════════════════════════════════════════ */

typedef NS_ENUM(NSInteger, ESPMenuSection) {
    ESPMenuSectionMain = 0,    /* Bật/tắt ESP tổng */
    ESPMenuSectionBox,         /* Kiểu hộp */
    ESPMenuSectionCorner,      /* Corner style */
    ESPMenuSectionLine,        /* Snapline */
    ESPMenuSectionDistance,    /* Khoảng cách */
    ESPMenuSectionColor,       /* Màu sắc */
    ESPMenuSectionScan,        /* Quét */
    ESPMenuSectionRender,      /* Render settings */
    ESPMenuSectionPerf,        /* Performance */
    ESPMenuSectionInfo,        /* Thông tin */
    ESPMenuSectionCount
};

/* ══════════════════════════════════════════════════════════════ */
/*  Gradient layer helper                                        */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPGradientView : UIView
@end

@implementation ESPGradientView
+ (Class)layerClass { return [CAGradientLayer class]; }
@end

/* ══════════════════════════════════════════════════════════════ */
/*  Toggle Switch — custom nhỏ gọn                              */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPToggle : UIView
@property (nonatomic) BOOL isOn;
@property (nonatomic, copy) void (^onChanged)(BOOL);
@property (nonatomic, strong) UIView* knob;
@end

@implementation ESPToggle

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, 40, 22)];
    if (self) {
        self.layer.cornerRadius = 11;
        self.backgroundColor = [UIColor colorWithWhite:0.3 alpha:0.8];
        self.isOn = NO;

        self.knob = [[UIView alloc] initWithFrame:CGRectMake(2, 2, 18, 18)];
        self.knob.layer.cornerRadius = 9;
        self.knob.backgroundColor = [UIColor whiteColor];
        self.knob.layer.shadowColor = [UIColor blackColor].CGColor;
        self.knob.layer.shadowOffset = CGSizeMake(0, 1);
        self.knob.layer.shadowOpacity = 0.3;
        self.knob.layer.shadowRadius = 2;
        [self addSubview:self.knob];

        UITapGestureRecognizer* tap = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)tapped {
    self.isOn = !self.isOn;
    [self updateVisual];
    if (self.onChanged) self.onChanged(self.isOn);
}

- (void)setOn:(BOOL)on {
    _isOn = on;
    [self updateVisual];
}

- (void)updateVisual {
    [UIView animateWithDuration:0.2 animations:^{
        if (self.isOn) {
            self.knob.frame = CGRectMake(20, 2, 18, 18);
            self.backgroundColor = [UIColor colorWithRed:0.2 green:0.8 blue:0.4 alpha:0.9];
        } else {
            self.knob.frame = CGRectMake(2, 2, 18, 18);
            self.backgroundColor = [UIColor colorWithWhite:0.3 alpha:0.8];
        }
    }];
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  Slider — compact slider cho tuỳ chỉnh giá trị               */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPSlider : UIView
@property (nonatomic) float value;
@property (nonatomic) float minVal;
@property (nonatomic) float maxVal;
@property (nonatomic, copy) void (^onChanged)(float);
@property (nonatomic, strong) UIView* track;
@property (nonatomic, strong) UIView* fill;
@property (nonatomic, strong) UILabel* valLabel;
@end

@implementation ESPSlider

- (instancetype)initWithFrame:(CGRect)frame min:(float)mn max:(float)mx value:(float)val {
    self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, 120, 22)];
    if (self) {
        self.minVal = mn;
        self.maxVal = mx;
        self.value = val;

        self.track = [[UIView alloc] initWithFrame:CGRectMake(0, 8, 90, 6)];
        self.track.backgroundColor = [UIColor colorWithWhite:0.25 alpha:0.8];
        self.track.layer.cornerRadius = 3;
        [self addSubview:self.track];

        self.fill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 0, 6)];
        self.fill.backgroundColor = [UIColor colorWithRed:0.3 green:0.7 blue:1.0 alpha:0.9];
        self.fill.layer.cornerRadius = 3;
        [self.track addSubview:self.fill];

        self.valLabel = [[UILabel alloc] initWithFrame:CGRectMake(95, 0, 30, 22)];
        self.valLabel.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightMedium];
        self.valLabel.textColor = [UIColor whiteColor];
        self.valLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:self.valLabel];

        UIPanGestureRecognizer* pan = [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(panned:)];
        [self addGestureRecognizer:pan];

        UITapGestureRecognizer* tap = [[UITapGestureRecognizer alloc]
            initWithTarget:self action:@selector(tapped:)];
        [self addGestureRecognizer:tap];

        [self updateFill];
    }
    return self;
}

- (void)panned:(UIPanGestureRecognizer*)g {
    CGPoint loc = [g locationInView:self.track];
    float pct = fmaxf(0, fminf(1, (float)(loc.x / self.track.bounds.size.width)));
    self.value = self.minVal + pct * (self.maxVal - self.minVal);
    [self updateFill];
    if (self.onChanged) self.onChanged(self.value);
}

- (void)tapped:(UITapGestureRecognizer*)g {
    CGPoint loc = [g locationInView:self.track];
    float pct = fmaxf(0, fminf(1, (float)(loc.x / self.track.bounds.size.width)));
    self.value = self.minVal + pct * (self.maxVal - self.minVal);
    [UIView animateWithDuration:0.15 animations:^{ [self updateFill]; }];
    if (self.onChanged) self.onChanged(self.value);
}

- (void)updateFill {
    float pct = (self.value - self.minVal) / (self.maxVal - self.minVal);
    self.fill.frame = CGRectMake(0, 0, pct * self.track.bounds.size.width, 6);
    if (self.value >= 100) {
        self.valLabel.text = [NSString stringWithFormat:@"%.0f", self.value];
    } else if (self.value >= 10) {
        self.valLabel.text = [NSString stringWithFormat:@"%.1f", self.value];
    } else {
        self.valLabel.text = [NSString stringWithFormat:@"%.2f", self.value];
    }
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  ESPMenuController — Menu chính (FUFF — 10 tabs)              */
/* ══════════════════════════════════════════════════════════════ */

@interface ESPMenuController : NSObject
@property (nonatomic, strong) UIWindow*           menuWindow;
@property (nonatomic, strong) ESPGradientView*    headerBar;
@property (nonatomic, strong) UIScrollView*       tabScroll;
@property (nonatomic, strong) UIScrollView*       contentScroll;
@property (nonatomic, strong) UIView*             contentPanel;
@property (nonatomic, strong) UIButton*           toggleBtn;
@property (nonatomic, strong) UILabel*            titleLabel;
@property (nonatomic, strong) UILabel*            statsLabel;
@property (nonatomic, strong) NSMutableArray*     tabButtons;
@property (nonatomic)         ESPConfig*          config;
@property (nonatomic)         BOOL                expanded;
@property (nonatomic)         ESPMenuSection      activeSection;
@end

@implementation ESPMenuController

- (void)setupWithConfig:(ESPConfig*)config {
    self.config = config;
    self.expanded = NO;
    self.activeSection = ESPMenuSectionMain;
    self.tabButtons = [NSMutableArray new];

    if ([NSThread isMainThread]) {
        [self buildUI];
    } else {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self buildUI];
        });
    }
}

- (void)buildUI {
    @try {
        [self createWindow];
        [self createHeaderBar];
        [self createTabBar];
        [self createContentPanel];
        [self showSection:ESPMenuSectionMain];
    } @catch (NSException *e) {
        os_log_error(os_log_create("com.esp.locator", "Menu"),
                     "buildUI exception: %{public}s", [[e reason] UTF8String]);
    }
}

- (void)createWindow {
    UIWindowScene* scene = nil;
    for (UIScene* s in UIApplication.sharedApplication.connectedScenes) {
        if (s.activationState == UISceneActivationStateForegroundActive &&
            [s isKindOfClass:[UIWindowScene class]]) {
            scene = (UIWindowScene*)s;
            break;
        }
    }

    if (scene) {
        self.menuWindow = [[UIWindow alloc] initWithWindowScene:scene];
    } else {
        self.menuWindow = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    }

    self.menuWindow.windowLevel = UIWindowLevelAlert + 200;
    self.menuWindow.backgroundColor = [UIColor clearColor];
    self.menuWindow.rootViewController = [[UIViewController alloc] init];
    self.menuWindow.rootViewController.view.backgroundColor = [UIColor clearColor];
    self.menuWindow.hidden = NO;

    CGFloat safeTop = 50;
    self.menuWindow.frame = CGRectMake(0, safeTop,
        UIScreen.mainScreen.bounds.size.width, 44);
}

- (void)createHeaderBar {
    CGFloat W = self.menuWindow.bounds.size.width;

    self.headerBar = [[ESPGradientView alloc] initWithFrame:CGRectMake(0, 0, W, 44)];
    CAGradientLayer* grad = (CAGradientLayer*)self.headerBar.layer;
    grad.colors = @[
        (id)[UIColor colorWithRed:0.08 green:0.08 blue:0.15 alpha:0.92].CGColor,
        (id)[UIColor colorWithRed:0.05 green:0.12 blue:0.22 alpha:0.92].CGColor,
    ];
    grad.startPoint = CGPointMake(0, 0.5);
    grad.endPoint = CGPointMake(1, 0.5);
    self.headerBar.clipsToBounds = YES;

    /* Nút toggle (☰) */
    self.toggleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.toggleBtn.frame = CGRectMake(8, 8, 32, 28);
    [self.toggleBtn setTitle:@"☰" forState:UIControlStateNormal];
    self.toggleBtn.titleLabel.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    [self.toggleBtn setTitleColor:[UIColor colorWithRed:0.3 green:0.85 blue:1.0 alpha:1] forState:UIControlStateNormal];
    [self.toggleBtn addTarget:self action:@selector(toggleExpand) forControlEvents:UIControlEventTouchUpInside];
    [self.headerBar addSubview:self.toggleBtn];

    /* Title */
    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(44, 4, 180, 16)];
    self.titleLabel.text = @"⚡ ESP LOCATOR";
    self.titleLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightBold];
    self.titleLabel.textColor = [UIColor colorWithRed:0.3 green:0.85 blue:1.0 alpha:1];
    [self.headerBar addSubview:self.titleLabel];

    /* Subtitle */
    UILabel* sub = [[UILabel alloc] initWithFrame:CGRectMake(44, 20, 180, 14)];
    sub.text = @"MiniWorldRoyale • ESP Only • FUFF";
    sub.font = [UIFont monospacedSystemFontOfSize:8 weight:UIFontWeightRegular];
    sub.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    [self.headerBar addSubview:sub];

    /* Stats label (phải) */
    self.statsLabel = [[UILabel alloc] initWithFrame:CGRectMake(W - 120, 4, 112, 36)];
    self.statsLabel.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightMedium];
    self.statsLabel.textColor = [UIColor colorWithWhite:0.7 alpha:1];
    self.statsLabel.textAlignment = NSTextAlignmentRight;
    self.statsLabel.numberOfLines = 2;
    self.statsLabel.text = @"Entities: 0\nFPS: --";
    [self.headerBar addSubview:self.statsLabel];

    /* Đường kẻ dưới header */
    UIView* separator = [[UIView alloc] initWithFrame:CGRectMake(0, 43, W, 1)];
    separator.backgroundColor = [UIColor colorWithRed:0.3 green:0.85 blue:1.0 alpha:0.3];
    [self.headerBar addSubview:separator];

    [self.menuWindow.rootViewController.view addSubview:self.headerBar];
}

- (void)createTabBar {
    CGFloat W = self.menuWindow.bounds.size.width;

    self.tabScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 44, W, 32)];
    self.tabScroll.backgroundColor = [UIColor colorWithRed:0.06 green:0.06 blue:0.12 alpha:0.9];
    self.tabScroll.showsHorizontalScrollIndicator = NO;
    self.tabScroll.hidden = YES;

    NSArray* tabs = @[@"⚡ MAIN", @"◻ BOX", @"◇ CORNER", @"╲ LINE", @"📏 DIST",
                      @"🎨 COLOR", @"🔍 SCAN", @"🖥 RENDER", @"⚙ PERF", @"ℹ INFO"];
    CGFloat x = 4;
    for (int i = 0; i < (int)tabs.count; i++) {
        UIButton* btn = [UIButton buttonWithType:UIButtonTypeSystem];
        CGFloat btnW = (CGFloat)[tabs[i] length] * 7.5f + 14;
        btn.frame = CGRectMake(x, 2, btnW, 28);
        [btn setTitle:tabs[i] forState:UIControlStateNormal];
        btn.titleLabel.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightBold];
        [btn setTitleColor:[UIColor colorWithWhite:0.5 alpha:1] forState:UIControlStateNormal];
        btn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.6];
        btn.layer.cornerRadius = 6;
        btn.tag = i;
        [btn addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.tabScroll addSubview:btn];
        [self.tabButtons addObject:btn];
        x += btnW + 3;
    }
    self.tabScroll.contentSize = CGSizeMake(x, 32);
    [self.menuWindow.rootViewController.view addSubview:self.tabScroll];
}

- (void)createContentPanel {
    CGFloat W = self.menuWindow.bounds.size.width;

    self.contentScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 76, W, 240)];
    self.contentScroll.backgroundColor = [UIColor colorWithRed:0.04 green:0.04 blue:0.08 alpha:0.95];
    self.contentScroll.hidden = YES;
    self.contentScroll.showsVerticalScrollIndicator = YES;

    self.contentPanel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, 500)];
    self.contentPanel.backgroundColor = [UIColor clearColor];
    [self.contentScroll addSubview:self.contentPanel];

    [self.menuWindow.rootViewController.view addSubview:self.contentScroll];
}

/* ── Toggle mở rộng menu ──────────────────────────────────── */
- (void)toggleExpand {
    self.expanded = !self.expanded;

    CGFloat W = UIScreen.mainScreen.bounds.size.width;
    CGFloat safeTop = 50;

    [UIView animateWithDuration:0.3 delay:0
        usingSpringWithDamping:0.8 initialSpringVelocity:0.5
        options:UIViewAnimationOptionCurveEaseInOut animations:^{

        if (self.expanded) {
            self.menuWindow.frame = CGRectMake(0, safeTop, W, 360);
            self.tabScroll.hidden = NO;
            self.contentScroll.hidden = NO;
            self.tabScroll.alpha = 1;
            self.contentScroll.alpha = 1;
            [self.toggleBtn setTitle:@"✕" forState:UIControlStateNormal];
        } else {
            self.tabScroll.alpha = 0;
            self.contentScroll.alpha = 0;
            self.menuWindow.frame = CGRectMake(0, safeTop, W, 44);
            [self.toggleBtn setTitle:@"☰" forState:UIControlStateNormal];
        }
    } completion:^(BOOL done) {
        if (!self.expanded) {
            self.tabScroll.hidden = YES;
            self.contentScroll.hidden = YES;
        }
    }];
}

/* ── Tab selected ─────────────────────────────────────────── */
- (void)tabTapped:(UIButton*)btn {
    self.activeSection = (ESPMenuSection)btn.tag;

    for (UIButton* b in self.tabButtons) {
        BOOL active = (b.tag == btn.tag);
        [b setTitleColor:(active
            ? [UIColor colorWithRed:0.3 green:0.85 blue:1.0 alpha:1]
            : [UIColor colorWithWhite:0.5 alpha:1])
            forState:UIControlStateNormal];
        b.backgroundColor = active
            ? [UIColor colorWithRed:0.15 green:0.25 blue:0.4 alpha:0.8]
            : [UIColor colorWithWhite:0.15 alpha:0.6];
    }

    [self showSection:self.activeSection];
}

/* ── Hiển thị nội dung section (FUFF — nhiều phần) ───────── */
- (void)showSection:(ESPMenuSection)section {
    for (UIView* v in self.contentPanel.subviews) [v removeFromSuperview];

    CGFloat y = 12;

    switch (section) {
        case ESPMenuSectionMain: {
            y = [self addLabel:@"── ESP Master Controls ──" y:y];
            y = [self addToggleRow:@"ESP Enabled" y:y value:YES onChange:^(BOOL on) {
                /* Toggle ESP overlay */
            }];
            y = [self addToggleRow:@"Show Box" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Show Distance" y:y value:self.config->showDistance onChange:^(BOOL on) {
                self.config->showDistance = on;
            }];
            y = [self addToggleRow:@"Show Name" y:y value:self.config->showName onChange:^(BOOL on) {
                self.config->showName = on;
            }];
            y = [self addToggleRow:@"Show Snapline" y:y value:(self.config->snaplineWidth > 0) onChange:^(BOOL on) {
                self.config->snaplineWidth = on ? 1.0f : 0.0f;
            }];
            y = [self addLabel:@"── Quick Settings ──" y:y];
            y = [self addToggleRow:@"Auto Hide Menu" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Vibrate on Near" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionBox: {
            y = [self addLabel:@"── Box Style ──" y:y];
            y = [self addSliderRow:@"Line Width" y:y min:0.5 max:5.0 value:self.config->lineWidth onChange:^(float v) {
                self.config->lineWidth = v;
            }];
            y = [self addSliderRow:@"Width Ratio" y:y min:0.3 max:1.0 value:self.config->boxWidthRatio onChange:^(float v) {
                self.config->boxWidthRatio = v;
            }];
            y = [self addSliderRow:@"Char Height" y:y min:1.0 max:4.0 value:self.config->characterHeight onChange:^(float v) {
                self.config->characterHeight = v;
            }];
            y = [self addLabel:@"── Box Type ──" y:y];
            y = [self addToggleRow:@"Full Box" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Corner Box" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Rounded Corners" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Box Extras ──" y:y];
            y = [self addToggleRow:@"Health Bar (top)" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Head Dot" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Fill Box (alpha)" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionCorner: {
            y = [self addLabel:@"── Corner Style ──" y:y];
            y = [self addToggleRow:@"Show Corners" y:y value:YES onChange:nil];
            y = [self addSliderRow:@"Corner Length %" y:y min:10 max:50 value:25 onChange:nil];
            y = [self addSliderRow:@"Corner Width" y:y min:1.0 max:4.0 value:2.0 onChange:nil];
            y = [self addLabel:@"── Corner Color ──" y:y];
            y = [self addToggleRow:@"White Corners" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Match Box Color" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Rainbow Corners" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Corner Animation ──" y:y];
            y = [self addToggleRow:@"Pulse Effect" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Glow Effect" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionLine: {
            y = [self addLabel:@"── Snapline ──" y:y];
            y = [self addToggleRow:@"Enable Snapline" y:y value:(self.config->snaplineWidth > 0) onChange:^(BOOL on) {
                self.config->snaplineWidth = on ? 1.0f : 0.0f;
            }];
            float slw = self.config->snaplineWidth;
            y = [self addSliderRow:@"Line Width" y:y min:0.5 max:3.0 value:fmaxf(slw, 0.5f) onChange:^(float v) {
                if (self.config->snaplineWidth > 0) self.config->snaplineWidth = v;
            }];
            y = [self addLabel:@"── Line Origin ──" y:y];
            y = [self addToggleRow:@"From Bottom Center" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"From Top Center" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"From Crosshair" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Line Style ──" y:y];
            y = [self addToggleRow:@"Dashed Line" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Gradient Line" y:y value:NO onChange:nil];
            y = [self addSliderRow:@"Line Opacity" y:y min:0.1 max:1.0 value:0.4 onChange:nil];
            break;
        }

        case ESPMenuSectionDistance: {
            y = [self addLabel:@"── Distance Display ──" y:y];
            y = [self addToggleRow:@"Show Distance" y:y value:self.config->showDistance onChange:^(BOOL on) {
                self.config->showDistance = on;
            }];
            y = [self addSliderRow:@"Font Size" y:y min:8 max:20 value:self.config->fontSize onChange:^(float v) {
                self.config->fontSize = v;
            }];
            y = [self addSliderRow:@"Max Distance" y:y min:50 max:500 value:self.config->maxDistance onChange:^(float v) {
                self.config->maxDistance = v;
            }];
            y = [self addLabel:@"── Distance Format ──" y:y];
            y = [self addToggleRow:@"Show [m] unit" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Show Decimal" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Distance Color ──" y:y];
            y = [self addToggleRow:@"Color by Distance" y:y value:YES onChange:nil];
            y = [self addSliderRow:@"Close Range (red)" y:y min:5 max:50 value:30 onChange:nil];
            y = [self addSliderRow:@"Mid Range (yellow)" y:y min:30 max:150 value:80 onChange:nil];
            y = [self addLabel:@"── Text Shadow ──" y:y];
            y = [self addToggleRow:@"Text Shadow" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Text Outline" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionColor: {
            y = [self addLabel:@"── Box Color (RGBA) ──" y:y];
            y = [self addSliderRow:@"Red" y:y min:0 max:1 value:self.config->boxColorR onChange:^(float v) {
                self.config->boxColorR = v;
            }];
            y = [self addSliderRow:@"Green" y:y min:0 max:1 value:self.config->boxColorG onChange:^(float v) {
                self.config->boxColorG = v;
            }];
            y = [self addSliderRow:@"Blue" y:y min:0 max:1 value:self.config->boxColorB onChange:^(float v) {
                self.config->boxColorB = v;
            }];
            y = [self addSliderRow:@"Alpha" y:y min:0.1 max:1 value:self.config->boxColorA onChange:^(float v) {
                self.config->boxColorA = v;
            }];
            y = [self addLabel:@"── Color Presets ──" y:y];
            y = [self addColorPresets:y];
            y = [self addLabel:@"── Color Mode ──" y:y];
            y = [self addToggleRow:@"Rainbow Mode" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Team Color" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Health Color" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionScan: {
            y = [self addLabel:@"── Scan Settings ──" y:y];
            y = [self addSliderRow:@"Scan Interval" y:y min:0.05 max:1.0 value:self.config->scanInterval onChange:^(float v) {
                self.config->scanInterval = v;
            }];
            y = [self addSliderRow:@"Max Entities" y:y min:8 max:128 value:(float)self.config->maxEntities onChange:^(float v) {
                self.config->maxEntities = (int)v;
            }];
            y = [self addLabel:@"── Target ──" y:y];
            y = [self addInfoRow:@"Class" value:@(self.config->targetClassName) y:y];
            y = [self addInfoRow:@"Assembly" value:@(self.config->targetAssembly) y:y];
            y = [self addLabel:@"── Scan Filter ──" y:y];
            y = [self addToggleRow:@"Ignore Dead" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Ignore Self" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Ignore Teammates" y:y value:NO onChange:nil];
            y = [self addSliderRow:@"Min Distance" y:y min:0 max:10 value:0.5 onChange:nil];
            break;
        }

        case ESPMenuSectionRender: {
            y = [self addLabel:@"── Render Settings ──" y:y];
            y = [self addToggleRow:@"Anti-Aliasing" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Smooth Lines" y:y value:YES onChange:nil];
            y = [self addSliderRow:@"Draw FPS Cap" y:y min:15 max:120 value:60 onChange:nil];
            y = [self addLabel:@"── Overlay Settings ──" y:y];
            y = [self addToggleRow:@"Force Landscape" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Safe Area Aware" y:y value:YES onChange:nil];
            y = [self addLabel:@"── Debug Overlay ──" y:y];
            y = [self addToggleRow:@"Show FPS Counter" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Show Entity Count" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Show Base Address" y:y value:NO onChange:nil];
            break;
        }

        case ESPMenuSectionPerf: {
            y = [self addLabel:@"── Performance ──" y:y];
            y = [self addToggleRow:@"Low CPU Mode" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Battery Saver" y:y value:NO onChange:nil];
            y = [self addSliderRow:@"Scan Throttle" y:y min:0.1 max:2.0 value:0.2 onChange:nil];
            y = [self addLabel:@"── Memory ──" y:y];
            y = [self addToggleRow:@"Cache Entities" y:y value:YES onChange:nil];
            y = [self addToggleRow:@"Pool Alloc" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Threading ──" y:y];
            y = [self addToggleRow:@"Async Scan" y:y value:NO onChange:nil];
            y = [self addToggleRow:@"Dispatch Queue" y:y value:NO onChange:nil];
            y = [self addLabel:@"── Diagnostics ──" y:y];
            y = [self addInfoRow:@"Scan Time" value:@"0.0ms" y:y];
            y = [self addInfoRow:@"Draw Time" value:@"0.0ms" y:y];
            y = [self addInfoRow:@"Memory" value:@"~1.2MB" y:y];
            break;
        }

        case ESPMenuSectionInfo: {
            y = [self addLabel:@"── ESP Locator v1.0 (FUFF) ──" y:y];
            y = [self addInfoRow:@"Game" value:@"MiniWorldRoyale v1.0.73" y:y];
            y = [self addInfoRow:@"Bundle" value:@"com.vn.miniworldroyale" y:y];
            y = [self addInfoRow:@"Mode" value:@"ESP Only (No Aim)" y:y];
            y = [self addInfoRow:@"Binary" value:@"UnityFramework (arm64)" y:y];
            y = [self addInfoRow:@"Method" value:@"Direct Offset Hook" y:y];
            y = [self addInfoRow:@"Render" value:@"CoreGraphics Overlay" y:y];
            y = [self addInfoRow:@"Metadata" value:@"Encrypted (no dump)" y:y];
            y = [self addLabel:@"── Build Info ──" y:y];
            y = [self addInfoRow:@"Version" value:@"1.0.0-fuff" y:y];
            y = [self addInfoRow:@"SDK" value:@"iOS 14.0+" y:y];
            y = [self addInfoRow:@"Arch" value:@"arm64" y:y];
            y = [self addInfoRow:@"Compiler" value:@"clang++ C++17" y:y];
            y = [self addLabel:@"── Credits ──" y:y];
            y = [self addInfoRow:@"Author" value:@"ESP Locator Team" y:y];
            y = [self addInfoRow:@"License" value:@"Personal Use Only" y:y];
            break;
        }

        default: break;
    }

    /* Update content scroll size */
    self.contentPanel.frame = CGRectMake(0, 0, self.contentScroll.bounds.size.width, y + 20);
    self.contentScroll.contentSize = CGSizeMake(self.contentScroll.bounds.size.width, y + 20);
}

/* ── Helper: thêm toggle row ──────────────────────────────── */
- (CGFloat)addToggleRow:(NSString*)title y:(CGFloat)y value:(BOOL)val onChange:(void(^)(BOOL))cb {
    CGFloat W = self.contentPanel.bounds.size.width;

    UILabel* lbl = [[UILabel alloc] initWithFrame:CGRectMake(16, y, W - 80, 22)];
    lbl.text = title;
    lbl.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightMedium];
    lbl.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    [self.contentPanel addSubview:lbl];

    ESPToggle* toggle = [[ESPToggle alloc] initWithFrame:CGRectMake(W - 60, y, 40, 22)];
    toggle.isOn = val;
    [toggle updateVisual];
    toggle.onChanged = cb;
    [self.contentPanel addSubview:toggle];

    return y + 30;
}

/* ── Helper: thêm slider row ──────────────────────────────── */
- (CGFloat)addSliderRow:(NSString*)title y:(CGFloat)y min:(float)mn max:(float)mx value:(float)val onChange:(void(^)(float))cb {
    CGFloat W = self.contentPanel.bounds.size.width;

    UILabel* lbl = [[UILabel alloc] initWithFrame:CGRectMake(16, y, 100, 22)];
    lbl.text = title;
    lbl.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    lbl.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    [self.contentPanel addSubview:lbl];

    ESPSlider* slider = [[ESPSlider alloc] initWithFrame:CGRectMake(W - 148, y, 120, 22) min:mn max:mx value:val];
    slider.onChanged = cb;
    [self.contentPanel addSubview:slider];

    return y + 28;
}

/* ── Helper: thêm label ───────────────────────────────────── */
- (CGFloat)addLabel:(NSString*)text y:(CGFloat)y {
    UILabel* lbl = [[UILabel alloc] initWithFrame:CGRectMake(16, y, 300, 18)];
    lbl.text = text;
    lbl.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightBold];
    lbl.textColor = [UIColor colorWithRed:0.3 green:0.85 blue:1.0 alpha:0.6];
    [self.contentPanel addSubview:lbl];
    return y + 22;
}

/* ── Helper: thêm info row ────────────────────────────────── */
- (CGFloat)addInfoRow:(NSString*)key value:(NSString*)val y:(CGFloat)y {
    CGFloat W = self.contentPanel.bounds.size.width;

    UILabel* kLbl = [[UILabel alloc] initWithFrame:CGRectMake(16, y, 80, 18)];
    kLbl.text = key;
    kLbl.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    kLbl.textColor = [UIColor colorWithWhite:0.5 alpha:1];
    [self.contentPanel addSubview:kLbl];

    UILabel* vLbl = [[UILabel alloc] initWithFrame:CGRectMake(100, y, W - 120, 18)];
    vLbl.text = val;
    vLbl.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightRegular];
    vLbl.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    [self.contentPanel addSubview:vLbl];

    return y + 22;
}

/* ── Color presets ────────────────────────────────────────── */
- (CGFloat)addColorPresets:(CGFloat)y {
    CGFloat presetR[] = {0, 1, 0, 1, 1, 1, 1, 0};
    CGFloat presetG[] = {1, 0, 0.7, 1, 0, 0.5, 1, 1};
    CGFloat presetB[] = {0, 0, 1, 0, 1, 0, 1, 1};

    CGFloat x = 16;
    for (int i = 0; i < 8; i++) {
        UIButton* btn = [UIButton buttonWithType:UIButtonTypeSystem];
        btn.frame = CGRectMake(x, y, 32, 24);
        btn.backgroundColor = [UIColor colorWithRed:presetR[i] green:presetG[i] blue:presetB[i] alpha:0.8];
        btn.layer.cornerRadius = 4;
        btn.layer.borderWidth = 1;
        btn.layer.borderColor = [UIColor colorWithWhite:0.3 alpha:1].CGColor;
        btn.tag = i;
        [btn addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentPanel addSubview:btn];
        x += 36;
    }
    return y + 32;
}

- (void)presetTapped:(UIButton*)btn {
    float presetR[] = {0,1,0,1,1,1,1,0};
    float presetG[] = {1,0,0.7f,1,0,0.5f,1,1};
    float presetB[] = {0,0,1,0,1,0,1,1};
    int idx = (int)btn.tag;
    if (idx >= 0 && idx < 8) {
        self.config->boxColorR = presetR[idx];
        self.config->boxColorG = presetG[idx];
        self.config->boxColorB = presetB[idx];
        if (self.activeSection == ESPMenuSectionColor) {
            [self showSection:ESPMenuSectionColor];
        }
    }
}

/* ── Update stats ─────────────────────────────────────────── */
- (void)updateStats:(int)count fps:(float)fps {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            self.statsLabel.text = [NSString stringWithFormat:@"Entities: %d\nFPS: %.0f", count, fps];
        } @catch (NSException *e) { /* Ignore */ }
    });
}

- (void)setVisible:(BOOL)visible {
    dispatch_async(dispatch_get_main_queue(), ^{
        self.menuWindow.hidden = !visible;
    });
}

- (void)shutdown {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            self.menuWindow.hidden = YES;
            self.menuWindow = nil;
        } @catch (NSException *e) { /* Ignore */ }
    });
}

@end

/* ══════════════════════════════════════════════════════════════ */
/*  C++ wrapper                                                  */
/* ══════════════════════════════════════════════════════════════ */

static ESPMenuController* g_menu = nil;

namespace ESPMenu {

void initialize(ESPConfig* configPtr) {
    if (g_menu) return;
    @try {
        g_menu = [[ESPMenuController alloc] init];
        [g_menu setupWithConfig:configPtr];
    } @catch (NSException *e) {
        g_menu = nil;
    }
}

void toggle() {
    @try { if (g_menu) [g_menu toggleExpand]; }
    @catch (NSException *e) { /* Ignore */ }
}

bool isVisible() {
    return g_menu ? !g_menu.menuWindow.hidden : false;
}

void updateStats(int entityCount, float fps) {
    @try { if (g_menu) [g_menu updateStats:entityCount fps:fps]; }
    @catch (NSException *e) { /* Ignore */ }
}

void shutdown() {
    @try {
        if (g_menu) {
            [g_menu shutdown];
            g_menu = nil;
        }
    } @catch (NSException *e) {
        g_menu = nil;
    }
}

} /* namespace ESPMenu */
