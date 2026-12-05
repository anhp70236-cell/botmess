// menu.h — menu noi kieu iOS
#pragma once
#import <UIKit/UIKit.h>

namespace Menu {
    void Install(UIView *host);
    bool HitTest(UIWindow *win, CGPoint p);
    void Toggle();
    void Show(bool on);
    bool Visible();
}
