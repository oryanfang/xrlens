// 通知到达 / 移除 / 打开 App（真机验证过）：
// - NCNotificationDispatcher -postNotificationWithRequest: / -withdrawNotificationWithRequest: 一一配对，主线程。
//   用户左滑清除、清除全部、点开通知、App 自己撤回都走 withdraw；横幅收起不走。键 (sectionIdentifier, notificationIdentifier)
// - 注销后约 3 秒内系统把现存通知重新 post 一遍，不需要另外枚举
// - SpringBoard -frontDisplayDidChange: 参数是 SBApplication（回主屏为 nil），同一次切换会调 1–3 次
// - 锁屏状态变化用 Darwin com.apple.springboard.lockstate：解锁回到同一个 App 时 frontDisplayDidChange 不一定再来
#import "XRLCommon.h"
#import "XRLLampController.h"
#include <fcntl.h>

@class NCNotificationDispatcher, SpringBoard;

static NSString *XRLReqString(id req, NSString *sel) {
    id v = XRLSafeCall(req, sel);
    return [v isKindOfClass:[NSString class]] ? v : nil;
}

%group XRLNotifications
%hook NCNotificationDispatcher
- (void)postNotificationWithRequest:(id)req {
    %orig;
    [[XRLLampController shared] notificationPosted:XRLReqString(req, @"notificationIdentifier")
                                            bundle:XRLReqString(req, @"sectionIdentifier")];
}
- (void)withdrawNotificationWithRequest:(id)req {
    %orig;
    [[XRLLampController shared] notificationWithdrawn:XRLReqString(req, @"notificationIdentifier")
                                               bundle:XRLReqString(req, @"sectionIdentifier")];
}
%end
%end

%group XRLFrontApp
%hook SpringBoard
- (void)frontDisplayDidChange:(id)display {
    %orig;
    id bundle = XRLSafeCall(display, @"bundleIdentifier");
    [[XRLLampController shared] setFrontApp:[bundle isKindOfClass:[NSString class]] ? bundle : nil];
}
%end
%end

static void XRLLockStateChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ [[XRLLampController shared] lockStateChanged]; });
}

#if XRL_DEBUG
// 调试版：SSH 建 / 删这个文件 = 插入 / 撤回一条假未读（测试用，不用真的发通知）
//   ssh root@iphone.local 'touch /rootfs/var/mobile/Library/Caches/com.xyrith.xrlens.fake-unread'
//   ssh root@iphone.local 'rm /rootfs/var/mobile/Library/Caches/com.xyrith.xrlens.fake-unread'
//   文件里写包名（一行一个）= 假装这些 App 各来一条：printf 'com.tencent.xin\ncom.apple.MobileSMS\n' > …fake-unread
// 监听目录的 vnode 事件，不轮询
#define XRL_FAKE_FILE @"/var/mobile/Library/Caches/com.xyrith.xrlens.fake-unread"
static void XRLWatchFakeUnread(void) {
    static dispatch_source_t source;
    int fd = open("/var/mobile/Library/Caches", O_EVTONLY);
    if (fd < 0) return;
    source = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, fd, DISPATCH_VNODE_WRITE, dispatch_get_main_queue());
    static BOOL present;
    dispatch_source_set_event_handler(source, ^{
        BOOL now = [NSFileManager.defaultManager fileExistsAtPath:XRL_FAKE_FILE];
        if (now == present) return;
        present = now;
        XRLDebugLog(@"fake unread %@", now ? @"on" : @"off");
        // 文件里可以写包名（一行一个），就假装这些 App 各来一条（截宣传图用）；空文件 = 一条「测试」
        static NSArray<NSString *> *posted;
        if (now) {
            NSString *text = [NSString stringWithContentsOfFile:XRL_FAKE_FILE encoding:NSUTF8StringEncoding error:nil];
            NSMutableArray *bundles = [NSMutableArray array];
            for (NSString *line in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
                NSString *b = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
                if (b.length) [bundles addObject:b];
            }
            if (!bundles.count) [bundles addObject:@"com.xyrith.xrlens.fake"];
            posted = bundles;
            for (NSString *b in bundles) [[XRLLampController shared] notificationPosted:[@"fake-" stringByAppendingString:b] bundle:b];
        } else {
            for (NSString *b in posted) [[XRLLampController shared] notificationWithdrawn:[@"fake-" stringByAppendingString:b] bundle:b];
            posted = nil;
        }
    });
    dispatch_source_set_cancel_handler(source, ^{ close(fd); });
    dispatch_resume(source);
}
#endif

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL notes = XRLResponds("NCNotificationDispatcher", @[@"postNotificationWithRequest:", @"withdrawNotificationWithRequest:"]);
    BOOL front = XRLResponds("SpringBoard", @[@"frontDisplayDidChange:"]);
    if (notes) %init(XRLNotifications);
    if (front) {
        %init(XRLFrontApp);
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, XRLLockStateChanged,
                                        CFSTR("com.apple.springboard.lockstate"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    }
#if XRL_DEBUG
    XRLWatchFakeUnread();
#endif
    XRLDebugLog(@"Notifications: dispatcher=%d frontApp=%d", notes, front);
}
