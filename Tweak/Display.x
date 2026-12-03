// 亮屏 / 熄屏 / 全天候显示（真机验证过）：
// - backlight state：1 = 亮屏，3 = 全天候显示（AOD 开着时熄屏），4 = 屏幕断电（AOD 关着时熄屏）
// - SBBacklightController -_notifyObserversDidTransitionToBacklightState:source: 每次切换后回调，-screenIsOn 给结果
// - 启动时的初始状态用 Darwin 通知 com.apple.springboard.hasBlankedScreen 的 state（0 = 亮，1 = 熄）
#import "XRLCommon.h"
#import "XRLLampController.h"
#import <notify.h>

@class SBBacklightController;

%group XRLDisplay
%hook SBBacklightController
- (void)_notifyObserversWillTransitionToBacklightState:(long long)state source:(long long)source {
    XRLDebugLog(@"backlight will state=%lld source=%lld", state, source);
    [NSNotificationCenter.defaultCenter postNotificationName:XRLBacklightWillChange object:nil userInfo:@{@"state": @(state)}];
    %orig;
}
- (void)_notifyObserversDidTransitionToBacklightState:(long long)state source:(long long)source {
    %orig;
    XRLDebugLog(@"backlight state=%lld source=%lld screenIsOn=%d", state, source, XRLSafeBool(self, @"screenIsOn", NO));
    BOOL on = XRLSafeBool(self, @"screenIsOn", state == 1);
    [[XRLLampController shared] setScreenOn:on alwaysOn:!on && state == 3];
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL ok = XRLResponds("SBBacklightController", @[@"_notifyObserversDidTransitionToBacklightState:source:",
                                                      @"_notifyObserversWillTransitionToBacklightState:source:", @"screenIsOn"]);
    if (ok) %init(XRLDisplay);

    int token = 0;
    if (notify_register_check("com.apple.springboard.hasBlankedScreen", &token) == NOTIFY_STATUS_OK) {
        uint64_t blanked = 0;
        notify_get_state(token, &blanked);
        notify_cancel(token);
        [[XRLLampController shared] setScreenOn:blanked == 0];
    }
    XRLDebugLog(@"Display: backlight=%d", ok);
}
