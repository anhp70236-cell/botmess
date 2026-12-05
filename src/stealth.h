// stealth.h - lop chong phat hien (mac dinh: khong hook libc)
#pragma once
#import <UIKit/UIKit.h>

namespace Stealth {
void Init();
void InstallPanic(UIView *host);
void ApplyScreenShield(bool on);
void Panic();
bool IsPanic();
void Restore();                 // hien lai sau panic
void StartAntiCheatPatcher();   // chi chay khi Config.patchActk = true
}
