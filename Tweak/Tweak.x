// xrlens 入口：读偏好、监听偏好变化。各信号模块在 Placement.x / Display.x / Privacy.x，灯由 XRLLampController 统一驱动。
// 通知在 Notifications.x：有未读才亮。
#import "XRLCommon.h"
#import "XRLLampController.h"
#import "XRLIconColor.h"
#import "XRLColor.h"

static void XRLPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    [[XRLPrefs shared] reload];
    XRLPrefs *p = [XRLPrefs shared];
    XRLDebugLog(@"prefs changed: enabled=%d clearOnOpen=%d onlyListed=%d listed=%@ appColors=%@", p.enabled,
                [p boolForKey:kXRLClearOnOpen fallback:YES], [p boolForKey:kXRLOnlyListed fallback:NO],
                [[p arrayForKey:kXRLListedApps] componentsJoinedByString:@","], [p dictionaryForKey:kXRLAppColors]);
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] prefsChanged]; });
}

static void XRLStatusRequested(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] statusRequested]; });
}
static void XRLClearAllRequested(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] clearAllUnread]; });
}
static void XRLTestRequested(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] postTestNotification]; });
}

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        [[XRLPrefs shared] reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRLPrefsChanged,
                                        CFSTR(XRL_PREFS_CHANGED), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRLStatusRequested,
                                        CFSTR(XRL_STATUS_REQUEST), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRLClearAllRequested,
                                        CFSTR(XRL_CLEAR_ALL), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRLTestRequested,
                                        CFSTR(XRL_TEST_NOTIFY), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        // 场景连上以后再建窗口
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            [[XRLLampController shared] update];
        }];
        XRLDebugLog(@"loaded: iOS %@, enabled=%d", UIDevice.currentDevice.systemVersion, [XRLPrefs shared].enabled);
#if XRL_DEBUG
        // 调试：看看收到过通知的 App 的图标主色取得对不对
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            for (NSString *b in [[XRLPrefs shared] arrayForKey:kXRLSeenApps]) {
                CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
                NSString *raw = XRLIconHexForBundle(b);
                double ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000;
                CFAbsoluteTime t1 = CFAbsoluteTimeGetCurrent();
                XRLIconHexForBundle(b);
                XRLDebugLog(@"icon color timing %@: first=%.2f ms cached=%.4f ms", b, ms, (CFAbsoluteTimeGetCurrent() - t1) * 1000);
                XRLDebugLog(@"icon color %@: raw=%@ lamp=%@ | %@", b, raw ?: @"none", raw ? XRLLampSafeHex(raw) : @"(category)", XRLIconDebugInfo(b));
            }
        });
#endif
    }
}
