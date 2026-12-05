// menu.mm — panel dieu khien kieu iOS (blur, switch, slider, FAB keo duoc)
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#include "menu.h"
#include "config.h"
#include "esp.h"
#include "stealth.h"

// ------------------------------------------------------------------ helpers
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

// ------------------------------------------------------------------ row: switch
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
- (void)changed {
    if (self.onChange) self.onChange(_sw.isOn);
}
- (void)setOn:(BOOL)on { _sw.on = on; }
@end

// ------------------------------------------------------------------ row: slider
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

// ------------------------------------------------------------------ FAB
@interface MWFab : UIView
@property (nonatomic, copy) void (^onTap)(void);
@end

@implementation MWFab {
    CAGradientLayer *_grad;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        self.layer.cornerRadius = f.size.width / 2;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.masksToBounds = NO;
        self.layer.shadowColor = UIColor.blackColor.CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 12;
        self.layer.shadowOffset = CGSizeMake(0, 4);

        _grad = [CAGradientLayer layer];
        _grad.frame = self.bounds;
        _grad.cornerRadius = f.size.width / 2;
        _grad.colors = @[(id)HexCol(0xFF2D55, 1.0).CGColor, (id)HexCol(0x7A0A2E, 1.0).CGColor];
        _grad.startPoint = CGPointMake(0, 0);
        _grad.endPoint = CGPointMake(1, 1);
        [self.layer addSublayer:_grad];

        UIImageView *ic = [[UIImageView alloc] initWithImage:
            [UIImage systemImageNamed:@"scope" withConfiguration:
                [UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightSemibold]]];
        ic.tintColor = UIColor.whiteColor;
        ic.center = CGPointMake(f.size.width / 2, f.size.height / 2);
        ic.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleLeftMargin |
                              UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleRightMargin;
        [self addSubview:ic];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)];
        [self addGestureRecognizer:tap];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
        [self addGestureRecognizer:pan];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
        lp.minimumPressDuration = 0.8;
        [self addGestureRecognizer:lp];
    }
    return self;
}
- (void)tapped { if (self.onTap) self.onTap(); }
- (void)panned:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint c = self.center;
    c.x += t.x; c.y += t.y;
    CGSize s = self.superview.bounds.size;
    c.x = MAX(34, MIN(s.width - 34, c.x));
    c.y = MAX(60, MIN(s.height - 60, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:self.superview];
}
- (void)hold:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (!Config::Get().panicTriple) return;
    if (Stealth::IsPanic()) Stealth::Restore(); else Stealth::Panic();
}
@end

// ------------------------------------------------------------------ panel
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
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.masksToBounds = YES;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = HexCol(0xFF2D55, 0.35).CGColor;

        _blur = [[UIVisualEffectView alloc] initWithEffect:
                 [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterialDark]];
        _blur.frame = self.bounds;
        _blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_blur];

        // header
        UILabel *title = [UILabel new];
        title.text = @"MWRE SHADOW HUD";
        title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
        title.textColor = HexCol(0xFF2D55, 1.0);
        title.translatesAutoresizingMaskIntoConstraints = NO;

        _status = [UILabel new];
        _status.text = @"idle";
        _status.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
        _status.textColor = HexCol(0x30D158, 0.9);
        _status.translatesAutoresizingMaskIntoConstraints = NO;

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        [close setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
        close.tintColor = HexCol(0xFFFFFF, 0.55);
        close.translatesAutoresizingMaskIntoConstraints = NO;
        [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];

        [_blur.contentView addSubview:title];
        [_blur.contentView addSubview:_status];
        [_blur.contentView addSubview:close];

        _seg = [[UISegmentedControl alloc] initWithItems:@[@"ESP", @"AIM", @"CÀI ĐẶT"]];
        _seg.selectedSegmentIndex = 0;
        _seg.translatesAutoresizingMaskIntoConstraints = NO;
        _seg.selectedSegmentTintColor = HexCol(0xFF2D55, 1.0);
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
            [close.widthAnchor constraintEqualToConstant:26],
            [close.heightAnchor constraintEqualToConstant:26],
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

        // chan chup man hinh (secure field trick) — chi anh huong cua so rieng nay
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

        CADisplayLink *l = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
        [l addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    return self;
}

- (void)dragged:(UIPanGestureRecognizer *)g {
    CGPoint t = [g translationInView:self.superview];
    CGPoint c = self.center;
    c.x += t.x;
    c.y += t.y;
    CGSize s = self.superview.bounds.size;
    c.x = MAX(self.bounds.size.width / 2 + 4, MIN(s.width - self.bounds.size.width / 2 - 4, c.x));
    c.y = MAX(self.bounds.size.height / 2 + 50, MIN(s.height - self.bounds.size.height / 2 - 4, c.y));
    self.center = c;
    [g setTranslation:CGPointZero inView:self.superview];
}

- (void)tick {
    if (!self.window) return;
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
    l.textAlignment = NSTextAlignmentLeft;
    return l;
}

- (void)clearStack {
    for (UIView *v in _stack.arrangedSubviews) {
        [_stack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
}

- (void)tabChanged {
    [self buildRows:(NSInteger)_seg.selectedSegmentIndex];
}

- (UILabel *)note:(NSString *)t {
    UILabel *l = [UILabel new];
    l.text = t;
    l.numberOfLines = 0;
    l.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    l.textColor = HexCol(0xFFFFFF, 0.45);
    return l;
}

- (void)buildRows:(NSInteger)tab {
    Settings &S = Config::Get();
    [self clearStack];

    if (tab == 0) {
        [_stack addArrangedSubview:[self section:@"ESP hiển thị"]];
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Bật ESP" sub:@"tắt = không đọc bộ nhớ" on:S.master];
            r.onChange = ^(BOOL v) { Config::Get().master = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Khung 2D" sub:@"" on:S.box];
            r.onChange = ^(BOOL v) { Config::Get().box = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Tên + Khoảng cách" sub:@"" on:S.name];
            r.onChange = ^(BOOL v) { Config::Get().name = v; Config::Get().dist = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Thanh máu" sub:@"" on:S.hp];
            r.onChange = ^(BOOL v) { Config::Get().hp = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Đường chỉ hướng" sub:@"" on:S.line];
            r.onChange = ^(BOOL v) { Config::Get().line = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Vòng FOV" sub:@"" on:S.fov];
            r.onChange = ^(BOOL v) { Config::Get().fov = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }

        [_stack addArrangedSubview:[self section:@"Đối tượng"]];
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Hiện Bot" sub:@"AI trong trận" on:S.bot];
            r.onChange = ^(BOOL v) { Config::Get().bot = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Hiện đồng đội" sub:@"màu xanh lá" on:S.team];
            r.onChange = ^(BOOL v) { Config::Get().team = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"Tầm xa (m)" min:30 max:800 value:S.maxDist
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.0f", v]; }];
            r.onChange = ^(double v) { Config::Get().maxDist = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
    } else if (tab == 1) {
        [_stack addArrangedSubview:[self section:@"Aimbot"]];
        [_stack addArrangedSubview:[self note:@"Bản này chỉ có ESP. Aimbot mình dựng sau khi bạn chốt: khóa tâm / kéo nhẹ / vùng đầu, và mức giật (snap) để không lộ."]];
        [_stack addArrangedSubview:[self section:@"Vùng FOV"]];
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"Bán kính FOV" min:80 max:600 value:S.fovRadius
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.0f", v]; }];
            r.onChange = ^(double v) { Config::Get().fovRadius = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Vẽ vòng FOV" sub:@"chỉ để canh, không bắn" on:S.fov];
            r.onChange = ^(BOOL v) { Config::Get().fov = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
    } else {
        [_stack addArrangedSubview:[self section:@"Hiển thị"]];
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"Cỡ chữ" min:8 max:20 value:S.fontSize
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.1f", v]; }];
            r.onChange = ^(double v) { Config::Get().fontSize = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"Độ dày khung" min:0.5 max:4 value:S.thick
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%.1f", v]; }];
            r.onChange = ^(double v) { Config::Get().thick = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSliderRow *r = [[MWSliderRow alloc] initWithTitle:@"Chiều cao đầu" min:-0.3 max:0.6 value:S.headOffset
                                                            fmt:^NSString *(double v) { return [NSString stringWithFormat:@"%+.2f", v]; }];
            r.onChange = ^(double v) { Config::Get().headOffset = (float)v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }

        [_stack addArrangedSubview:[self section:@"Stealth"]];
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Nhịp quét ngẫu nhiên" sub:@"chống fingerprint timing" on:S.randomTiming];
            r.onChange = ^(BOOL v) { Config::Get().randomTiming = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Chặn chụp/quay màn hình" sub:@"ẩn overlay khi record" on:S.screenShield];
            r.onChange = ^(BOOL v) {
                Config::Get().screenShield = v;
                Stealth::ApplyScreenShield(v);
                SaveSoon();
            };
            [_stack addArrangedSubview:r];
        }
        {
            MWSwitchRow *r = [[MWSwitchRow alloc] initWithTitle:@"Panic (3 ngón giữ 1.2s)" sub:@"ẩn toàn bộ ngay lập tức" on:S.panicTriple];
            r.onChange = ^(BOOL v) { Config::Get().panicTriple = v; SaveSoon(); };
            [_stack addArrangedSubview:r];
        }
    }
}

@end

// ------------------------------------------------------------------ state
namespace {
MWFab   *g_fab = nil;
MWPanel *g_panel = nil;
UIView  *g_host = nil;
bool     g_installed = false;
CGPoint  g_panelCenter;
}

namespace Menu {

void Install(UIView *host) {
    if (g_installed) return;
    g_installed = true;
    g_host = host;

    CGSize s = host.bounds.size;
    Settings &S = Config::Get();

    // FAB
    g_fab = [[MWFab alloc] initWithFrame:CGRectMake(s.width - 76, s.height * 0.42, 58, 58)];
    g_fab.onTap = ^{ Menu::Toggle(); };
    g_fab.hidden = S.hideFab;
    [host addSubview:g_fab];

    // panel
    CGFloat pw = MIN(330.f, s.width - 36.f);
    CGFloat ph = MIN(520.f, s.height - 120.f);
    g_panel = [[MWPanel alloc] initWithFrame:CGRectMake((s.width - pw) / 2, (s.height - ph) / 2, pw, ph)];
    g_panel.hidden = true;
    [host addSubview:g_panel];
    g_panelCenter = g_panel.center;
    if (S.menuX > 0 && S.menuY > 0) {
        CGPoint c = CGPointMake(S.menuX, S.menuY);
        c.x = MAX(pw / 2 + 8, MIN(s.width - pw / 2 - 8, c.x));
        c.y = MAX(ph / 2 + 60, MIN(s.height - ph / 2 - 8, c.y));
        g_panel.center = c;
    }

    Stealth::ApplyScreenShield(S.screenShield);
    Stealth::InstallPanic(host);
}

void Show(bool on) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!g_panel) return;
        g_panel.hidden = !on;
        Config::Get().menuVisible = on;
        if (!on) {
            Config::Get().menuX = g_panel.center.x;
            Config::Get().menuY = g_panel.center.y;
        }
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
    if (g_fab && !Config::Get().hideFab && CGRectContainsPoint(g_fab.frame, p)) return true;
    if (g_panel && !g_panel.hidden && CGRectContainsPoint(g_panel.frame, p)) return true;
    return false;
}

} // namespace Menu
