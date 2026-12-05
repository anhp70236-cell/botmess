// overlay.h — cua so trong suot ve ESP (khong chan cam ung cua game)
#pragma once
#import <UIKit/UIKit.h>

namespace Overlay {
    void   Start();
    void   Stop();
    UIView* RootView();      // view cha cho menu (cung cua so)
    void   SetInteractive(bool on);
    void   SetHidden(bool hidden);
    bool   IsRunning();
}
