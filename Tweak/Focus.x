// 专注模式（真机验证过）：
// - DNDStateService -remoteService:didReceiveDoNotDisturbStateUpdate: 状态变化时在后台线程给 SpringBoard 的多个 client 各调一次
// - 启动时用 +serviceForClientIdentifier: + -queryCurrentStateWithError: 查一次当前状态（注销时可能正开着专注）
// 专注不影响记账，只在 Arbiter 层按「专注模式时」规则决定亮不亮
#import "XRLCommon.h"
#import "XRLLampController.h"

@class DNDStateService;

static void XRLFocusFromState(id state, NSString *why) {
    if (!state) return;
    BOOL active = XRLSafeBool(state, @"isActive", NO);
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] setFocusActive:active reason:why]; });
}

%group XRLFocus
%hook DNDStateService
- (void)remoteService:(id)service didReceiveDoNotDisturbStateUpdate:(id)update {
    %orig;
    XRLFocusFromState(XRLSafeCall(update, @"state"), @"update");
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL ok = XRLResponds("DNDStateService", @[@"remoteService:didReceiveDoNotDisturbStateUpdate:", @"queryCurrentStateWithError:"]) &&
              XRLClassResponds("DNDStateService", @[@"serviceForClientIdentifier:"]);
    if (!ok) {
        XRLDebugLog(@"Focus: skipped");
        return;
    }
    %init(XRLFocus);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        // SpringBoard 自己用的 client（真机上观察到的），不新造 client，免得权限不认
        id service = ((id (*)(id, SEL, id))objc_msgSend)(XRLClass("DNDStateService"), NSSelectorFromString(@"serviceForClientIdentifier:"),
                                                         @"com.apple.springboard.donotdisturb.notifications");
        NSError *err = nil;
        id state = service ? ((id (*)(id, SEL, NSError **))objc_msgSend)(service, NSSelectorFromString(@"queryCurrentStateWithError:"), &err) : nil;
        XRLDebugLog(@"Focus: initial query service=%p state=%@ err=%@", service, state ? @"ok" : @"nil", err);
        XRLFocusFromState(state, @"initial");
    });
    XRLDebugLog(@"Focus: installed");
}
