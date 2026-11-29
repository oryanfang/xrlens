// 系统隐私指示灯（真机验证过）：
// SBRecordingIndicatorManager -setIndicatorVisible: 在系统绿点 / 橙点出现和消失时回调。
// 灯和系统点在灵动岛里的同一个位置：系统点在显示，灯就隐藏。
#import "XRLCommon.h"
#import "XRLLampController.h"

@class SBRecordingIndicatorManager;

%group XRLPrivacy
%hook SBRecordingIndicatorManager
- (void)setIndicatorVisible:(BOOL)visible {
    // 先让灯让开，再让系统点出现
    if (visible) [[XRLLampController shared] setPrivacyIndicatorVisible:YES];
    %orig;
    if (!visible) [[XRLLampController shared] setPrivacyIndicatorVisible:NO];
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL ok = XRLResponds("SBRecordingIndicatorManager", @[@"setIndicatorVisible:"]);
    if (ok) %init(XRLPrivacy);
    XRLDebugLog(@"Privacy: indicator=%d", ok);
}
