#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "menu.h"
#include "config.h"
#include "esp.h"
#include "stealth.h"

static UIColor *HexCol(uint32_t v, CGFloat a) {
    return [UIColor colorWithRed:((v >> 16) & 0xFF) / 255.0
                           green:((v >> 8) & 0xFF) / 255.0
                            blue:(v & 0xFF) / 255.0
                           alpha:a];
}

static void SaveSoon(void) {
    static NSUInteger pending = 0;
    pending++;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (pending) { Config::Save(); pending = 0; }
    });
}

static void QuickToggleAllESP(void) {
    Settings &S = Config::Get();
    BOOL next = !S.master;
    S.master = next;
    if (next) {
        S.box = true;
        S.name = true;
        S.dist = true;
        S.hp = true;
        S.line = true;
        S.bot = true;
    }
    SaveSoon();
}

@interface MWSwitchRow : UIView
@property (nonatomic, copy) void (^onChange)(BOOL);
- (instancetype)initWithTitle:(NSString *)title sub:(NSString *)sub on:(BOOL)on;
@end

@implementation MWSwitchRow {
    UILabel *_sub;
    UISwitch *_sw;
}
- (instancetype)initWithTitle:(NSString *)title sub:(NSString *)sub on:(BOOL)on {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *l = [UILabel new];
        l.text = title;
        l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        l.textColor = UIColor.whiteColor;
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:l];

        _sub = [UILabel new];
        _sub.text = sub;
        _sub.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
        _sub.textColor = HexCol(0xFFFFFF, 0.45);
        _sub.translatesAutoresizingMaskIntoConstraints = NO;
        _sub.hidden = (sub.length == 0);
        [self addSubview:_sub];

        _sw = [UISwitch new];
        _sw.onTintColor = HexCol(0xFF2D55, 1.0);
        _sw.on = on;
        _sw.translatesAutoresizingMaskIntoConstraints = NO;
        [_sw addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_sw];

        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [l.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
            [_sub.leadingAnchor constraintEqualToAnchor:l.leadingAnchor],
            [_sub.topAnchor constraintEqualToAnchor:l.bottomAnchor constant:1],
            [_sub.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10],
            [_sw.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_sw.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [l.trailingAnchor constraintLessThanOrEqualToAnchor:_sw.leadingAnchor constant:-8],
        ]];
    }
    return self;
}
- (void)changed { if (self.onChange) self.onChange(_sw.isOn); }
- (void)setOn:(BOOL)on { _sw.on = on; }
@end

@interface MWSliderRow : UIView
@property (nonatomic, copy) void (^onChange)(double);
- (instancetype)initWithTitle:(NSString *)title min:(double)mn max:(double)mx value:(double)v fmt:(NSString *(^)(double))fmt;
@end

@implementation MWSliderRow {
    UILabel *_val;
    UISlider *_sl;
    NSString *(^_fmt)(double);
}
- (instancetype)initWithTitle:(NSString *)title min:(double)mn max:(double)mx value:(double)v fmt:(NSString *(^)(double))fmt {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _fmt = [fmt copy];

        UILabel *l = [UILabel new];
        l.text = title;
        l.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        l.textColor = HexCol(0xFFFFFF, 0.85);
        l.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:l];

        _val = [UILabel new];
        _val.text = fmt(v);
        _val.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
        _val.textColor = HexCol(0xFF2D55, 1.0);
        _val.textAlignment = NSTextAlignmentRight;
        _val.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_val];

        _sl = [UISlider new];
        _sl.minimumValue = mn; _sl.maximumValue = mx; _sl.value = v;
        _sl.minimumTrackTintColor = HexCol(0xFF2D55, 1.0);
        _sl.translatesAutoresizingMaskIntoConstraints = NO;
        [_sl addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
        [self addSubview:_sl];

        [NSLayoutConstraint activateConstraints:@[
            [l.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [l.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [_val.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_val.centerYAnchor constraintEqualToAnchor:l.centerYAnchor],
            [_sl.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_sl.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_sl.topAnchor constraintEqualToAnchor:l.bottomAnchor constant:2],
            [_sl.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
        ]];
    }
    return self;
}
- (void)changed {
    _val.text = _fmt(_sl.value);
    if (self.onChange) self.onChange(_sl.value);
}
@end

// Nut tang hinh chi hien trong tran (alpha 0.08), cham 1 lan bat/tat full ESP, giu lau mo bang cai dat
@interface MWFab : UIView
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onHold)(void);
@end

@implementation MWFab {
    UIView *_dot;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
        self.layer.cornerRadius = f.size.width / 2;
        self.layer.borderWidth = 0.5;
        self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
        self.alpha = 0.12;

        _dot = [[UIView alloc] initWithFrame:CGRectMake((f.size.width - 6) / 2, (f.size.height - 6) / 2, 6, 6)];
        _dot.layer.cornerRadius = 3;
        _dot.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.35];
        [self addSubview:_dot];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:tap];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        [self addGestureRecognizer:pan];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
        lp.minimumPressDuration = 0.75;
        [self addGestureRecognizer:lp];
    }
    return self;
}
- (void)syncState {
    BOOL inMatch = Esp::InMatch();
    self.hidden = (!inMatch || Config::Get().hideFab || Stealth::IsPanic());
    if (!self.hidden) {
        _dot.backgroundColor = Config::Get().master
            ? [UIColor colorWithRed:0.18 green:0.85 blue:0.42 alpha:0.55]
            : [UIColor colorWithWhite:1.0 alpha:0.25];
    }
}
- (void)tapped {
    if (self.onTap) self.onTap();
    [self syncState];
}
- (void)panned:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint c = self.center;
    c.x += t.x; c.y += t.y;
    CGSize s = self.superview.bounds.size;
    c.x = MAX(20, MIN(s.width - 20, c.x));
    c.y = MAX(40, MIN(s.height - 40, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:self.superview];
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (self.onHold) self.onHold();
}
@end

@interface MWPanel : UIView
@end

@implementation MWPanel {
    UIVisualEffectView *_blur;
    UIScrollView *_scroll;
    UIStackView *_stack;
    UILabel *_status;
    UITextField *_shield;
    UISegmentedControl *_seg;
}

- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = 22;
        if (@available(iOS 13.0, *)) {
            self.layer.cornerCurve = kCACornerCurveContinuous;
        }
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = HexCol(0xFF2D55, 0.35).CGColor;

        UIBlurEffectStyle style = UIBlurEffectStyleDark;
        if (@available(iOS 13.0, *)) {
            style = UIBlurEffectStyleSystemChromeMaterialDark;
        }
        _blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:style]];
        _blur.frame = self.bounds;
        _blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_blur];

        UILabel *title = [UILabel new];
        title.text = @"MWRE STEALTH";
        title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        title.textColor = HexCol(0xFF2D55, 1.0);
        title.translatesAutoresizingMaskIntoConstraints = NO;

        _status = [UILabel new];
        _status.text = @"standby";
        _status.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
        _status.textColor = HexCol(0x30D158, 0.9);
        _status.translatesAutoresizingMaskIntoConstraints = NO;

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        [close setTitle:@"X" forState:UIControlStateNormal];
        close.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
        close.tintColor = HexCol(0xFFFFFF, 0.75);
        close.translatesAutoresizingMaskIntoConstraints = NO;
        [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

        [_blur.contentView addSubview:title];
        [_blur.contentView addSubview:_status];
        [_blur.contentView addSubview:close];

        _seg = [[UISegmentedControl alloc] initWithItems:@[@"ESP", @"C\u00C0I \u0110\u1EB6T"]];
        _seg.selectedSegmentIndex = 0;
        _seg.translatesAutoresizingMaskIntoConstraints = NO;
        if (@available(iOS 13.0, *)) {
            _seg.selectedSegmentTintColor = HexCol(0xFF2D55, 1.0);
        }
        _seg.backgroundColor = HexCol(0xFFFFFF, 0.06);
        [_seg setTitleTextAttributes:@{NSForegroundColorAttributeName: HexCol(0xFFFFFF, 0.85),
                                       NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold]}
                            forState:UIControlStateNormal];
        [_seg setTitleTextAttributes:@{NSForegroundColorAttributeName: UIColor.whiteColor,
                                       NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightBold]}
                            forState:UIControlStateSelected];
        [_seg addTarget:self action:@selector(tabChanged) forControlEvents:UIControlEventValueChanged];
        [_blur.contentView addSubview:_seg];

        _scroll = [UIScrollView new];
        _scroll.showsVerticalScrollIndicator = NO;
        _scroll.translatesAutoresizingMaskIntoConstraints = NO;
        [_blur.contentView addSubview:_scroll];

        _stack = [UIStackView new];
        _stack.axis = UILayoutConstraintAxisVertical;
        _stack.spacing = 4;
        _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [_scroll addSubview:_stack];

        [NSLayoutConstraint activateConstraints:@[
            [title.leadingAnchor constraintEqualToAnchor:_blur.contentView.leadingAnchor constant:16],
            [title.topAnchor constraintEqualToAnchor:_blur.contentView.topAnchor constant:14],
            [_status.leadingAnchor constraintEqualToAnchor:title.trailingAnchor constant:8],
            [_status.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [close.trailingAnchor constraintEqualToAnchor:_blur.contentView.trailingAnchor constant:-12],
            [close.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [close.widthAnchor constraintEqualToConstant:28],
            [close.heightAnchor constraintEqualToConstant:28],
            [_seg.leadingAnchor constraintEqualToAnchor:_blur.contentView.leadingAnchor constant:14],
            [_seg.trailingAnchor constraintEqualToAnchor:_blur.contentView.trailingAnchor constant:-14],
            [_seg.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:10],
            [_seg.heightAnchor constraintEqualToConstant:30],
            [_scroll.leadingAnchor constraintEqualToAnchor:_blur.contentView.leadingAnchor],
            [_scroll.trailingAnchor constraintEqualToAnchor:_blur.contentView.trailingAnchor],
            [_scroll.topAnchor constraintEqualToAnchor:_seg.bottomAnchor constant:8],
            [_scroll.bottomAnchor constraintEqualToAnchor:_blur.contentView.bottomAnchor],
            [_stack.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor constant:16],
            [_stack.trailingAnchor constraintEqualToAnchor:_scroll.trailingAnchor constant:-16],
            [_stack.topAnchor constraintEqualToAnchor:_scroll.topAnchor constant:4],
            [_stack.bottomAnchor constraintEqualToAnchor:_scroll.bottomAnchor constant:-16],
            [_stack.widthAnchor constraintEqualToAnchor:_scroll.widthAnchor constant:-32],
        ]];

        _shield = [UITextField new];
        _shield.secureTextEntry = YES;
        _shield.userInteractionEnabled = NO;
        _shield.translatesAutoresizingMaskIntoConstraints = NO;
        [_blur.contentView addSubview:_shield];
        [NSLayoutConstraint activateConstraints:@[
            [_shield.widthAnchor constraintEqualToConstant:1],
            [_shield.heightAnchor constraintEqualToConstant:1],
            [_shield.trailingAnchor constraintEqualToAnchor:_blur.contentView.trailingAnchor],
            [_shield.bottomAnchor constraintEqualToAnchor:_blur.contentView.bottomAnchor],
        ]];

        UIPanGestureRecognizer *drag =
            [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
        [self addGestureRecognizer:drag];

        [self buildRows:0];
    }
    return self;
}

- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint c = self.center;
    c.x += t.x; c.y += t.y;
    CGSize s = self.superview.bounds.size;
    c.x = MAX(self.bounds.size.width / 2 + 4, MIN(s.width - self.bounds.size.width / 2 - 4, c.x));
    c.y = MAX(self.bounds.size.height / 2 + 40, MIN(s.height - self.bounds.size.height / 2 - 4, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:self.superview];
}

- (void)refreshStatus {
    size_t n = Esp::Snapshot().size();
    _status.text = [NSString stringWithFormat:@"%@ %zu", Esp::InGame() ? @"in-match" : @"lobby", n];
    _status.textColor = Esp::InGame() ? HexCol(0x30D158, 0.95) : HexCol(0xFF9F0A, 0.95);
}

- (void)close {
    self.hidden = YES;
    Config::Get().menuVisible = false;
    Config::Get().menuX = self.center.x;
    Config::Get().menuY = self.center.y;
    SaveSoon();
}

- (UILabel *)section:(NSString *)t {
    UILabel *l = [UILabel new];
    l.text = [t uppercaseString];
    l.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
    l.textColor = HexCol(0xFFFFFF, 0.38);
    [l.heightAnchor constraintEqualToConstant:24].active = YES;
    return l;
}

- (void)clearStack {
    for (UIView *v in _stack.arrangedSubviews) {
        [_stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
}

- (void)tabChanged { [self buildRows:(NSInteger)_seg.selectedSegmentIndex]; }

- (void)buildRows:(NSInteger)tab {
    Settings &S = Config::Get();
    [self clearStack];

    if (tab == 0) {
        [_stack addArrangedSubview:[self section:@"ESP \u0110\u1ECBnh V\u1ECB"]];
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"B\u1EADt ESP trong tr\u1EADn" sub:@"T\u1EF1 \u1EA9n ngo\u00E0i s\u1EA3nh" on:S.master];
            r.onChange = ^(BOOL v) { Config::Get().master = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Khung 2D" sub:@"" on:S.box];
            r.onChange = ^(BOOL v) { Config::Get().box = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"T\u00EAn + Kho\u1EA3ng c\u00E1ch" sub:@"" on:S.name];
            r.onChange = ^(BOOL v) { Config::Get().name = v; Config::Get().dist = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Thanh m\u00E1u" sub:@"" on:S.hp];
            r.onChange = ^(BOOL v) { Config::Get().hp = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"\u0110\u01B0\u1EDDng ch\u1EC9 h\u01B0\u1EDBng" sub:@"" on:S.line];
            r.onChange = ^(BOOL v) { Config::Get().line = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Hi\u1EC7n Bot" sub:@"" on:S.bot];
            r.onChange = ^(BOOL v) { Config::Get().bot = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Hi\u1EC7n \u0111\u1ED3ng \u0111\u1ED9i" sub:@"" on:S.team];
            r.onChange = ^(BOOL v) { Config::Get().team = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"T\u1EA7m xa (m)" min:30 max:800 value:S.maxDist
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.0f", v]; }];
            r.onChange = ^(double v) { Config::Get().maxDist = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
    } else {
        [_stack addArrangedSubview:[self section:@"B\u1EA3o V\u1EC7 & \u1EA8n M\u00ECnh"]];
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Ch\u1EB7n ch\u1EE5p/quay m\u00E0n h\u00ECnh" sub:@"\u1EA8n overlay khi record" on:S.screenShield];
            r.onChange = ^(BOOL v) {
                Config::Get().screenShield = v;
                Stealth::ApplyScreenShield(v);
                SaveSoon();
            };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Panic (3 ng\u00F3n gi\u1EEF 1s)" sub:@"\u1EA8n s\u1EA1ch ngay l\u1EADp t\u1EE9c" on:S.panicTriple];
            r.onChange = ^(BOOL v) { Config::Get().panicTriple = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"C\u1EE1 ch\u1EEF" min:8 max:20 value:S.fontSize
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.1f", v]; }];
            r.onChange = ^(double v) { Config::Get().fontSize = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"\u0110\u1ED9 d\u00E0y khung" min:0.5 max:4 value:S.thick
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.1f", v]; }];
            r.onChange = ^(double v) { Config::Get().thick = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
    }
}

@end

@interface MWGestureHub : NSObject
+ (instancetype)shared;
- (void)onDoubleTwoFinger:(UITapGestureRecognizer *)g;
- (void)onSyncTimer:(NSTimer *)t;
@end

namespace {
MWFab   *g_fab = nil;
MWPanel *g_panel = nil;
UIView  *g_host = nil;
bool     g_installed = false;
}

@implementation MWGestureHub
+ (instancetype)shared {
    static MWGestureHub *s = nil;
    if (!s) s = [MWGestureHub new];
    return s;
}
- (void)onDoubleTwoFinger:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    if (!Esp::InMatch()) return;
    QuickToggleAllESP();
    if (g_fab) [g_fab syncState];
}
- (void)onSyncTimer:(NSTimer *)t {
    (void)t;
    if (g_fab) [g_fab syncState];
    if (g_panel && !g_panel.hidden) {
        if (!Esp::InMatch()) {
            g_panel.hidden = YES;
        } else {
            [g_panel refreshStatus];
        }
    }
}
@end

namespace Menu {

void Install(UIView *host) {
    if (g_installed && g_host == host) return;
    g_installed = true;
    g_host = host;

    CGSize s = host.bounds.size;
    Settings &S = Config::Get();

    // Mac dinh tat ESP khi moi mo game; chi bat khi vao tran
    S.master = false;

    g_fab = [[MWFab alloc] initWithFrame:CGRectMake(s.width - 36, s.height * 0.45, 28, 28)];
    g_fab.hidden = YES;
    g_fab.onTap = ^{ QuickToggleAllESP(); };
    g_fab.onHold = ^{ if (Esp::InMatch()) Menu::Toggle(); };
    [host addSubview:g_fab];

    CGFloat pw = MIN(310.f, s.width - 36.f);
    CGFloat ph = MIN(440.f, s.height - 120.f);
    g_panel = [[MWPanel alloc] initWithFrame:CGRectMake((s.width - pw) / 2, (s.height - ph) / 2, pw, ph)];
    g_panel.hidden = YES;
    [host addSubview:g_panel];

    UITapGestureRecognizer *dt2 = [[UITapGestureRecognizer alloc] initWithTarget:[MWGestureHub shared]
                                                                          action:@selector(onDoubleTwoFinger:)];
    dt2.numberOfTouchesRequired = 2;
    dt2.numberOfTapsRequired = 2;
    dt2.cancelsTouchesInView = NO;
    [host addGestureRecognizer:dt2];

    NSTimer *sync = [NSTimer scheduledTimerWithTimeInterval:0.6
                                                     target:[MWGestureHub shared]
                                                   selector:@selector(onSyncTimer:)
                                                   userInfo:nil
                                                    repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:sync forMode:NSRunLoopCommonModes];

    Stealth::ApplyScreenShield(true);
    Stealth::InstallPanic(host);
}

void Show(bool on) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_panel) return;
        g_panel.hidden = !on;
        Config::Get().menuVisible = on;
        if (on) [g_panel refreshStatus];
    });
}

void Toggle() {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_panel) return;
        Show(g_panel.hidden);
    });
}

bool Visible() { return g_panel && !g_panel.hidden; }

bool HitTest(UIWindow *win, CGPoint p) {
    if (!g_installed) return false;
    if (g_fab && !g_fab.hidden && CGRectContainsPoint(g_fab.frame, p)) return true;
    if (g_panel && !g_panel.hidden && CGRectContainsPoint(g_panel.frame, p)) return true;
    return false;
}

}  // namespace Menu