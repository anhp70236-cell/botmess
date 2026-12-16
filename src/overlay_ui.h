#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface DumperOverlayController : NSObject
+ (instancetype)shared;
- (void)installOverlay;
@end
