// 灵动岛位置与形态（真机验证过）：
// - SBSystemApertureController -initWithWindowScene: 在 tweak 加载之后调用 → 抓实例，读 -defaultIslandFrameInCoordinateSpace:
// - SBRecordingIndicatorManager -setSystemApertureEmpty: 只在灵动岛有没有内容变化时回调 → 「静止形态」信号
#import "XRLCommon.h"
#import "XRLLampController.h"

@class SBSystemApertureController, SBRecordingIndicatorManager;

%group XRLPlacementAperture
%hook SBSystemApertureController
- (id)initWithWindowScene:(id)scene {
    id r = %orig;
    [[XRLLampController shared] setApertureController:r];
    return r;
}
%end
%end

%group XRLPlacementEmpty
%hook SBRecordingIndicatorManager
- (void)setSystemApertureEmpty:(BOOL)empty {
    %orig;
    [[XRLLampController shared] setApertureEmpty:XRLSafeBool(self, @"isSystemApertureEmpty", empty)];
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL frame = XRLResponds("SBSystemApertureController", @[@"initWithWindowScene:", @"defaultIslandFrameInCoordinateSpace:"]);
    BOOL empty = XRLResponds("SBRecordingIndicatorManager", @[@"setSystemApertureEmpty:", @"isSystemApertureEmpty"]);
    if (frame) %init(XRLPlacementAperture);
    if (empty) %init(XRLPlacementEmpty);
    XRLDebugLog(@"Placement: islandFrame=%d apertureEmpty=%d", frame, empty);
}
