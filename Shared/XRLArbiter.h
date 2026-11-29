// 「此刻灯该不该亮、亮在哪一侧、亮的是什么」的优先级裁决。纯函数，所有状态都从参数进来，方便单测。
#import <Foundation/Foundation.h>
#import "XRLKeys.h"

typedef NS_ENUM(NSInteger, XRLDisplayState) {
    XRLDisplayOff = 0,
    XRLDisplayAOD = 1,   // 全天候显示：灯照常显示，但约 1 Hz 刷新，控制器改成常亮 + 颜色轮流
    XRLDisplayOn  = 2,
};

// 隐私指示灯占了哪一侧（相对灵动岛）。Unknown = 有指示灯但判断不出位置 → 为安全起见隐藏
typedef NS_ENUM(NSInteger, XRLPrivacyState) {
    XRLPrivacyNone    = 0,
    XRLPrivacyRight   = 1,
    XRLPrivacyLeft    = 2,
    XRLPrivacyBoth    = 3,
    XRLPrivacyUnknown = 4,
};

typedef NS_ENUM(NSInteger, XRLLampSource) {
    XRLLampSourceNone = 0,
    XRLLampSourceNotifications = 2,   // 1 原来是「预览」，已删；数值写进状态文件，不改其他的
    XRLLampSourceLowBattery,
    XRLLampSourceCharging,
    XRLLampSourceFull,
};

typedef struct {
    BOOL enabled;
    XRLDisplayState display;
    XRLPrivacyState privacy;
    BOOL apertureIdle;          // 灵动岛是静止形态（没有计时器 / 音乐 / 展开）
    BOOL quietActive;           // 定时关闭的时段内：什么都不亮
    BOOL hasUnread;             // 已经过了名单过滤
    BOOL focusActive;
    XRLFocusRule focusRule;
    BOOL chargeLampOn;
    BOOL charging;
    BOOL batteryFull;
    BOOL lowBatteryLampOn;
    BOOL lowBattery;            // 电量已低于阈值
    XRLLampSide preferredSide;
} XRLArbiterInput;

typedef struct {
    BOOL visible;
    XRLLampSide side;
    XRLLampSource source;
} XRLArbiterOutput;

XRLArbiterOutput XRLArbitrate(XRLArbiterInput in);

// 定时：start / end 是当天的分钟数（0–1439），可以跨午夜（23:00–7:00）。start == end 视为全天。
// 返回现在（nowMinute）在不在时段内；nextChange 填距离下一个边界还有几分钟（1–1440）
BOOL XRLQuietWindowContains(NSInteger start, NSInteger end, NSInteger nowMinute, NSInteger *minutesToNextChange);
