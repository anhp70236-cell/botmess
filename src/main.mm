#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import 
"
stealth.h
"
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
static void MWRScheduleAutoOpen(void) { if (g_mwrBooted) return; g_mwrBooted = YES; MWRInitMultiLayerShield(); dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ g_MwrShieldReady = true; MWRInstallOverlay(); MWRSetMenuVisible(YES); }); }
__attribute__((constructor)) static void MWRBootEntry(void) { MWRInitMultiLayerShield(); dispatch_async(dispatch_get_main_queue(), ^{ MWRScheduleAutoOpen(); NSNotificationCenter *nc = [NSNotificationCenter defaultCenter]; [nc addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) { (void)n; g_MwrAppActive = true; if (g_MwrShieldReady) MWRInstallOverlay(); }]; [nc addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *n) { (void)n; g_MwrAppActive = false; }]; }); }
