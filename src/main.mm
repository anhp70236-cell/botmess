#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
extern 
"
C
"
 void MWRInstallOverlay(void);
extern 
"
C
"
 void MWRSetMenuVisible(BOOL visible);
static BOOL g_mwrBooted = NO;
static void MWRScheduleAutoOpen(void) { if (g_mwrBooted) return; g_mwrBooted = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ MWRInstallOverlay(); MWRSetMenuVisible(YES); }); }
__attribute__((constructor)) static void MWRBootEntry(void) { dispatch_async(dispatch_get_main_queue(), ^{ MWRScheduleAutoOpen(); [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) { (void)note; MWRInstallOverlay(); }]; }); }
