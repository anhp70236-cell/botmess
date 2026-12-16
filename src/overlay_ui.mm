#import "overlay_ui.h"
#include "mhy_dumper.hpp"
#include "std_dumper.hpp"
#include "safe_mem.hpp"
#include "zip_writer.hpp"

#include <stdio.h>
#include <stdlib.h>

static volatile bool g_is_dumping = false;

static void ui_dispatch_status(NSString *msg, float progress, BOOL done, NSString *zipPath) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:@"IL2CPPDumperStatusNotification"
                          object:nil
                        userInfo:@{
                            @"status": msg ?: @"",
                            @"progress": @(progress),
                            @"done": @(done),
                            @"zipPath": zipPath ?: @""
                        }];
    });
}

static void progress_trampoline(const char *status_utf8, float progress) {
    NSString *s = status_utf8 ? [NSString stringWithUTF8String:status_utf8] : @"";
    ui_dispatch_status(s, progress, NO, nil);
}

static void run_dump_async(void) {
    if (g_is_dumping) return;
    g_is_dumping = true;
    ui_dispatch_status(@"Đang tìm UnityFramework / metadata...", 0.02f, NO, nil);

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        ImageRange img;
        if (!find_unity_image(img)) {
            ui_dispatch_status(@"Lỗi: Không tìm thấy UnityFramework / libil2cpp!", 0.0f, YES, nil);
            g_is_dumping = false;
            return;
        }

        NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
        NSString *docsDir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *workDir = [docsDir stringByAppendingPathComponent:@"IL2CPPDump"];
        [[NSFileManager defaultManager] createDirectoryAtPath:workDir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];

        NSString *csPath = [workDir stringByAppendingPathComponent:@"dump.cs"];
        NSString *jsonPath = [workDir stringByAppendingPathComponent:@"script.json"];
        NSString *sumPath = [workDir stringByAppendingPathComponent:@"summary.txt"];
        NSString *logPath = [workDir stringByAppendingPathComponent:@"dump_log.txt"];
        NSString *zipPath = [docsDir stringByAppendingPathComponent:@"IL2CPPDump.zip"];

        FILE *cs_file = fopen([csPath UTF8String], "w");
        FILE *json_file = fopen([jsonPath UTF8String], "w");
        FILE *sum_file = fopen([sumPath UTF8String], "w");
        FILE *log_file = fopen([logPath UTF8String], "w");

        if (!cs_file || !json_file || !sum_file || !log_file) {
            if (cs_file) fclose(cs_file);
            if (json_file) fclose(json_file);
            if (sum_file) fclose(sum_file);
            if (log_file) fclose(log_file);
            ui_dispatch_status(@"Lỗi tạo file trong Documents!", 0.0f, YES, nil);
            g_is_dumping = false;
            return;
        }

        // Large stdio buffers for fast non-blocking disk writes
        setvbuf(cs_file, nullptr, _IOFBF, 262144);
        setvbuf(json_file, nullptr, _IOFBF, 262144);

        const char *bundle_cstr = bundlePath ? [bundlePath UTF8String] : "";
        DumpStats stats = {0, 0, 0, 0};
        bool ok = false;

        if (is_mhy_petit_planet(img, bundle_cstr)) {
            ok = dump_mhy_petit_planet(img, bundle_cstr, cs_file, json_file, sum_file, log_file, stats, progress_trampoline);
        } else if (has_standard_il2cpp_api()) {
            ok = dump_standard_il2cpp(img, cs_file, json_file, sum_file, log_file, stats, progress_trampoline);
        } else {
            fprintf(log_file, "[ERROR] Neither MHY01 metadata nor standard il2cpp_* API was found.\n");
            ok = false;
        }

        fprintf(sum_file,
                "Total Classes: %llu\nTotal Methods: %llu\nMethods With RVA: %llu\nTotal Fields: %llu\n",
                (unsigned long long)stats.classes,
                (unsigned long long)stats.methods,
                (unsigned long long)stats.methods_with_rva,
                (unsigned long long)stats.fields);

        fclose(cs_file);
        fclose(json_file);
        fclose(sum_file);
        fclose(log_file);

        if (!ok) {
            ui_dispatch_status(@"Dump thất bại. Kiểm tra lại game đã load xong chưa.", 0.0f, YES, nil);
            g_is_dumping = false;
            return;
        }

        ui_dispatch_status(@"Đang nén IL2CPPDump.zip...", 0.96f, NO, nil);
        const char *paths[4] = {[csPath UTF8String], [jsonPath UTF8String], [sumPath UTF8String], [logPath UTF8String]};
        const char *names[4] = {"dump.cs", "script.json", "summary.txt", "dump_log.txt"};
        bool zipped = create_zip_from_files([zipPath UTF8String], paths, names, 4);

        if (zipped) {
            NSDictionary *attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:zipPath error:nil];
            double mb = [attrs fileSize] / (1024.0 * 1024.0);
            NSString *msg = [NSString stringWithFormat:@"Xong! %llu cls | %llu RVA | %llu fields (%.2f MB)",
                             (unsigned long long)stats.classes,
                             (unsigned long long)stats.methods_with_rva,
                             (unsigned long long)stats.fields,
                             mb];
            ui_dispatch_status(msg, 1.0f, YES, zipPath);
        } else {
            ui_dispatch_status(@"Lỗi nén file ZIP!", 0.0f, YES, nil);
        }

        g_is_dumping = false;
    });
}

@interface DumperOverlayController ()
@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIProgressView *progressBar;
@property (nonatomic, strong) UIButton *startButton;
@property (nonatomic, strong) UIButton *shareButton;
@property (nonatomic, strong) UIButton *toggleButton;
@property (nonatomic, strong) NSString *latestZipPath;
@property (nonatomic, assign) BOOL expanded;
@end

@implementation DumperOverlayController

+ (instancetype)shared {
    static DumperOverlayController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[DumperOverlayController alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(onStatusNotification:)
                                                     name:@"IL2CPPDumperStatusNotification"
                                                   object:nil];
    }
    return self;
}

- (UIWindow *)activeWindow {
    if (@available(iOS 13.0, *)) {
        for (UIWindowScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (scene.activationState == UISceneActivationStateForegroundActive ||
                scene.activationState == UISceneActivationStateForegroundInactive) {
                for (UIWindow *w in scene.windows) {
                    if (w.isKeyWindow) return w;
                }
                if (scene.windows.count > 0) return scene.windows.firstObject;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    return [UIApplication sharedApplication].keyWindow ?: [UIApplication sharedApplication].windows.firstObject;
#pragma clang diagnostic pop
}

- (void)installOverlay {
    UIWindow *win = [self activeWindow];
    if (!win) return;
    if (self.panel) {
        if (self.panel.superview != win) {
            [win addSubview:self.panel];
        }
        [win bringSubviewToFront:self.panel];
        return;
    }

    self.expanded = YES;
    self.panel = [[UIView alloc] initWithFrame:CGRectMake(20, 60, 286, 172)];
    self.panel.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.90];
    self.panel.layer.cornerRadius = 12;
    self.panel.layer.borderWidth = 1.2;
    self.panel.layer.borderColor = [UIColor colorWithRed:0.20 green:0.72 blue:1.0 alpha:0.85].CGColor;
    self.panel.layer.zPosition = 99999;

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self.panel addGestureRecognizer:pan];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, 224, 22)];
    self.titleLabel.text = @"IL2CPP Dumper (MHY01)";
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.panel addSubview:self.titleLabel];

    self.toggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.toggleButton.frame = CGRectMake(246, 6, 30, 24);
    [self.toggleButton setTitle:@"—" forState:UIControlStateNormal];
    [self.toggleButton setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
    [self.toggleButton addTarget:self action:@selector(togglePanel) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.toggleButton];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(12, 34, 262, 38)];
    self.statusLabel.text = @"Sẵn sàng. Bấm /start để dump toàn bộ class & offset.";
    self.statusLabel.textColor = [UIColor colorWithWhite:0.92 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:11.5];
    self.statusLabel.numberOfLines = 2;
    [self.panel addSubview:self.statusLabel];

    self.progressBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progressBar.frame = CGRectMake(12, 78, 262, 4);
    self.progressBar.progress = 0.0f;
    self.progressBar.progressTintColor = [UIColor colorWithRed:0.20 green:0.75 blue:1.0 alpha:1.0];
    self.progressBar.trackTintColor = [UIColor colorWithWhite:0.25 alpha:1.0];
    [self.panel addSubview:self.progressBar];

    self.startButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.startButton.frame = CGRectMake(12, 94, 126, 36);
    self.startButton.backgroundColor = [UIColor colorWithRed:0.15 green:0.55 blue:0.95 alpha:1.0];
    self.startButton.layer.cornerRadius = 8;
    [self.startButton setTitle:@"/start" forState:UIControlStateNormal];
    [self.startButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.startButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
    [self.startButton addTarget:self action:@selector(onStartTap) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.startButton];

    self.shareButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.shareButton.frame = CGRectMake(148, 94, 126, 36);
    self.shareButton.backgroundColor = [UIColor colorWithRed:0.18 green:0.72 blue:0.42 alpha:1.0];
    self.shareButton.layer.cornerRadius = 8;
    [self.shareButton setTitle:@"Chia sẻ ZIP" forState:UIControlStateNormal];
    [self.shareButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.shareButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
    self.shareButton.enabled = NO;
    self.shareButton.alpha = 0.45;
    [self.shareButton addTarget:self action:@selector(onShareTap) forControlEvents:UIControlEventTouchUpInside];
    [self.panel addSubview:self.shareButton];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(12, 138, 262, 22)];
    hint.text = @"Kéo để di chuyển • Lưu ZIP vào Tệp (Files)";
    hint.textColor = [UIColor colorWithWhite:0.65 alpha:1.0];
    hint.font = [UIFont systemFontOfSize:10];
    [self.panel addSubview:hint];

    [win addSubview:self.panel];
}

- (void)onStatusNotification:(NSNotification *)note {
    NSDictionary *info = note.userInfo;
    NSString *status = info[@"status"];
    float progress = [info[@"progress"] floatValue];
    BOOL done = [info[@"done"] boolValue];
    NSString *zipPath = info[@"zipPath"];

    self.statusLabel.text = status;
    self.progressBar.progress = progress;
    if (done) {
        self.startButton.enabled = YES;
        self.startButton.alpha = 1.0;
        if (zipPath.length > 0) {
            self.latestZipPath = zipPath;
            self.shareButton.enabled = YES;
            self.shareButton.alpha = 1.0;
        }
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    CGPoint tr = [pan translationInView:self.panel.superview];
    self.panel.center = CGPointMake(self.panel.center.x + tr.x, self.panel.center.y + tr.y);
    [pan setTranslation:CGPointZero inView:self.panel.superview];
}

- (void)togglePanel {
    self.expanded = !self.expanded;
    CGRect f = self.panel.frame;
    if (self.expanded) {
        f.size.width = 286;
        f.size.height = 172;
        self.titleLabel.text = @"IL2CPP Dumper (MHY01)";
        [self.toggleButton setTitle:@"—" forState:UIControlStateNormal];
        self.toggleButton.frame = CGRectMake(246, 6, 30, 24);
    } else {
        f.size.width = 128;
        f.size.height = 36;
        self.titleLabel.text = @"IL2CPP";
        [self.toggleButton setTitle:@"+" forState:UIControlStateNormal];
        self.toggleButton.frame = CGRectMake(92, 6, 30, 24);
    }
    self.panel.frame = f;
    for (UIView *sub in self.panel.subviews) {
        if (sub != self.titleLabel && sub != self.toggleButton) {
            sub.hidden = !self.expanded;
        }
    }
}

- (void)onStartTap {
    self.startButton.enabled = NO;
    self.startButton.alpha = 0.5;
    self.shareButton.enabled = NO;
    self.shareButton.alpha = 0.45;
    self.progressBar.progress = 0.0f;
    run_dump_async();
}

- (void)onShareTap {
    if (!self.latestZipPath) return;
    NSURL *url = [NSURL fileURLWithPath:self.latestZipPath];
    if (![[NSFileManager defaultManager] fileExistsAtPath:self.latestZipPath]) return;

    UIActivityViewController *vc = [[UIActivityViewController alloc] initWithActivityItems:@[url]
                                                                     applicationActivities:nil];
    UIViewController *root = [self activeWindow].rootViewController;
    while (root.presentedViewController) {
        root = root.presentedViewController;
    }
    if (!root) return;

    if ([[UIDevice currentDevice] userInterfaceIdiom] == UIUserInterfaceIdiomPad) {
        vc.popoverPresentationController.sourceView = self.shareButton;
        vc.popoverPresentationController.sourceRect = self.shareButton.bounds;
    }
    [root presentViewController:vc animated:YES completion:nil];
}

@end
