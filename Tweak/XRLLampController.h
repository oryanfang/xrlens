// 灯的总控：收集各信号（亮屏、灵动岛、隐私指示灯、偏好），交给 XRLArbitrate 裁决，再驱动窗口和动画。
// 只在主线程用。
#import <UIKit/UIKit.h>

extern NSString *const XRLDarkLampStateChanged;
// 背光即将切换（Display.x 发，userInfo @"state" = 目标 backlight state）。藏 / 显时钟要赶在切换动画之前
extern NSString *const XRLBacklightWillChange;

@interface XRLLampController : NSObject

+ (instancetype)shared;

// 信号（各 .x 文件的 hook 调用）
- (void)setScreenOn:(BOOL)on;                       // Display.x
- (void)setScreenOn:(BOOL)on alwaysOn:(BOOL)aod;    // Display.x：两个一起改，避免中间态闪一下；aod = 熄屏但处在全天候显示（backlight state 3）
- (void)setApertureEmpty:(BOOL)empty;               // Placement.x
- (void)setApertureController:(id)controller;       // Placement.x：用来读灵动岛默认 frame
- (void)setPrivacyIndicatorVisible:(BOOL)visible;   // Privacy.x
- (void)prefsChanged;                               // Tweak.x
- (void)statusRequested;                            // Tweak.x：设置页要状态卡
- (void)clearAllUnread;                             // Tweak.x：设置页「全部标为已读」
- (void)postTestNotification;                       // Tweak.x：设置页「测试」
- (void)setBatteryPlugged:(BOOL)plugged full:(BOOL)full level:(float)level;   // Battery.m（level 0–1，-1 = 未知）
- (void)setFocusActive:(BOOL)active reason:(NSString *)reason;             // Focus.x

// 通知（Notifications.x）
- (void)notificationPosted:(NSString *)notificationID bundle:(NSString *)bundleID;
- (void)notificationWithdrawn:(NSString *)notificationID bundle:(NSString *)bundleID;
- (void)setFrontApp:(NSString *)bundleID;           // nil = 主屏 / 锁屏
- (void)lockStateChanged;

// 按当前状态重新裁决（信号变化后自动调用；也可以在启动完成时手动调一次）
- (void)update;

// 熄屏显示（AlwaysOn.x）：强制全天候显示是否生效、此刻是否在全天候显示里。变化时发 XRLDarkLampStateChanged
@property (nonatomic, readonly) BOOL darkLampWanted;
// 熄屏呼吸不是「8 秒」：实时渲染断言不自动失效（AlwaysOn.x），由这里到时间 / 亮屏时放掉
@property (nonatomic, readonly) BOOL liveRenderingUnlimited;

@property (nonatomic, readonly) BOOL inAlwaysOn;
@property (nonatomic, readonly) BOOL screenOnForAlwaysOn;   // 屏幕亮着
- (void)setUserAlwaysOnEnabled:(BOOL)enabled;     // AlwaysOn.x：用户自己有没有开全天候显示

#if XRL_DEBUG || XRL_PROBE
// 调试：把灯的投影链路状态写进日志
- (void)logChain:(NSString *)reason;
#endif
#if XRL_DEBUG
// 调试：耗电测试日志里的状态（屏幕 / AOD / 灯 / 未读数 / 熄屏显示 / 呼吸档）
- (NSString *)batteryLogState;
#endif

@end
