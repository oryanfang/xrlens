// 所有偏好键集中在这里。Tweak、Prefs、make_plists.py 用同一套名字（改名要三处一起改）。
#pragma once
#import <Foundation/Foundation.h>

#define XRL_PREFS_DOMAIN   @"com.xyrith.xrlens"
#define XRL_PREFS_CHANGED  "com.xyrith.xrlens/prefschanged"
// 设置页状态卡：设置页发 STATUS_REQUEST，SpringBoard 写 XRL_STATUS_FILE 再发 STATUS_UPDATED；之后 2 分钟内状态变化也会写
#define XRL_STATUS_REQUEST "com.xyrith.xrlens/status-request"
#define XRL_STATUS_UPDATED "com.xyrith.xrlens/status"
#define XRL_STATUS_FILE    @"/var/mobile/Library/Caches/com.xyrith.xrlens.status.plist"
#define XRL_CLEAR_ALL      "com.xyrith.xrlens/clear-all"   // 全部标为已读：把现在的未读都当已读（不动通知中心）
#define XRL_TEST_NOTIFY    "com.xyrith.xrlens/test"        // 测试：一条 10 秒的测试未读
#define XRL_TEST_BUNDLE    @"com.xyrith.xrlens.test"

// 总开关（默认开，即时生效）
static NSString *const kXRLEnabled          = @"enabled";

// 样式
static NSString *const kXRLMode             = @"lampMode";        // XRLLampMode，默认呼吸
static NSString *const kXRLPeriod           = @"lampPeriod";      // 秒，1–8，默认 3
static NSString *const kXRLBrightness       = @"lampBrightness";  // 0.25–1，默认 0.8
static NSString *const kXRLSize             = @"lampSize";        // 相对系统隐私点直径，0.5–1.5，默认 1
static NSString *const kXRLSide             = @"lampSide";        // XRLLampSide。0.1.0 灯在灵动岛内，设置页不再提供；保留给以后

// App
static NSString *const kXRLOnlyListed       = @"onlyListedApps";  // BOOL，默认关（= 全部 App）
static NSString *const kXRLListedApps       = @"listedApps";      // [bundleID]
static NSString *const kXRLAppColors        = @"appColors";       // {bundleID: "#RRGGBB"}
static NSString *const kXRLSeenApps         = @"seenApps";        // [bundleID]，SpringBoard 写，设置页读
static NSString *const kXRLColorSource      = @"colorSource";     // XRLColorSource，默认按分类
static NSString *const kXRLColorMessages    = @"colorMessages";   // 分类默认色，"#RRGGBB"
static NSString *const kXRLColorSocial      = @"colorSocial";
static NSString *const kXRLColorMail        = @"colorMail";
static NSString *const kXRLColorOther       = @"colorOther";     // 「其他」：没归进任何分类的 App
// 用户的分类 [{id, name?, color?, apps:[bundleID], genres:[App Store 分类号], exclude:[bundleID]}]。
// 归类：先看 apps（手选的，按顺序第一个含它的分类）；都没有再按 App Store 分类匹配 genres（exclude 里的不算）。
// 没有这个键时用内置六类（见 XRLPrefs -categories），颜色读上面的旧键。name 为空 = 用内置名字
static NSString *const kXRLCategories       = @"categories";

// 定时不亮
static NSString *const kXRLQuietEnabled     = @"quietEnabled";    // BOOL，默认关
static NSString *const kXRLQuietStart       = @"quietStart";      // 当天分钟数，默认 23:00
static NSString *const kXRLQuietEnd         = @"quietEnd";        // 当天分钟数，默认 7:00
#define XRL_QUIET_START_DEFAULT (23 * 60)
#define XRL_QUIET_END_DEFAULT   (7 * 60)

// 规则
static NSString *const kXRLClearOnOpen      = @"clearOnOpen";     // BOOL，默认开：打开 App 就当它的通知已读（照顾不自己清通知的 App）
static NSString *const kXRLFocusRule        = @"focusRule";       // XRLFocusRule，默认照常亮
static NSString *const kXRLChargeLamp       = @"chargeLamp";      // BOOL，默认关
static NSString *const kXRLChargeColor      = @"chargeColor";
static NSString *const kXRLFullColor        = @"fullColor";
static NSString *const kXRLLowBatteryLamp   = @"lowBatteryLamp";  // BOOL，默认关
static NSString *const kXRLLowBatteryColor  = @"lowBatteryColor"; // "#RRGGBB"，默认 XRL_COLOR_LOWBAT
static NSString *const kXRLLowBatteryLevel  = @"lowBatteryLevel"; // 0.05–0.5，默认 0.2

// Beta
static NSString *const kXRLAODLowPower      = @"betaAODLowPower"; // BOOL：低电量模式下也强制熄屏显示（默认 NO = 跟随系统不亮）
static NSString *const kXRLAODRestLamp      = @"betaAODRestLamp"; // BOOL：熄屏呼吸到时间后常亮（默认 NO = 熄灭，强制的熄屏显示会让屏幕断电）
static NSString *const kXRLAODBreathe       = @"betaAODBreathe";  // 秒：熄屏后呼吸多久。0 = 约 8 秒后定格（默认），60 / 300，-1 = 一直（很费电）
static NSString *const kXRLDarkLamp         = @"betaDarkLamp";    // BOOL，默认关：没开全天候显示时，有未读就临时进入「只有灯」的全天候显示

// 关于页
static NSString *const kXRLAllowAllColors   = @"allowAllColors";  // BOOL，默认关：打开后不再拦和系统指示灯相近的颜色
static NSString *const kXRLPrefsLanguage    = @"prefsLanguage";   // 0 跟随系统 / 1 中文 / 2 English

typedef NS_ENUM(NSInteger, XRLLampMode) {
    XRLLampModeBreathe = 0,
    XRLLampModeBlink   = 1,
    XRLLampModeSteady  = 2,
};

typedef NS_ENUM(NSInteger, XRLLampSide) {
    XRLLampSideRight = 0,
    XRLLampSideLeft  = 1,
};

typedef NS_ENUM(NSInteger, XRLColorSource) {
    XRLColorSourceCategory = 0,   // 按分类（信息 / 社交 / 邮件 / 其他）
    XRLColorSourceIcon     = 1,   // 按 App 图标主色，取不到时退回分类色
};

typedef NS_ENUM(NSInteger, XRLFocusRule) {
    XRLFocusRuleKeepLit  = 0,
    XRLFocusRuleSuppress = 1,
};

// 数值范围与默认值（设置页滑块、Tweak 读取时的钳制都用这里）
#define XRL_PERIOD_DEFAULT      3.0
#define XRL_PERIOD_MIN          1.0
#define XRL_PERIOD_MAX          8.0
#define XRL_BRIGHTNESS_DEFAULT  0.8
#define XRL_BRIGHTNESS_MIN      0.25
#define XRL_BRIGHTNESS_MAX      1.0
#define XRL_SIZE_DEFAULT        1.0
#define XRL_SIZE_MIN            0.5
#define XRL_SIZE_MAX            1.5   // 200% 在真机上超出了灵动岛里的位置，所以上限 150%
#define XRL_LOWBAT_DEFAULT      0.2
#define XRL_LOWBAT_MIN          0.05
#define XRL_LOWBAT_MAX          0.5

// 防烧屏：同一批未读这么久没有新通知、也没被看，亮度降到 XRL_DIM_FACTOR（仍受最低亮度限制）
#define XRL_DIM_AFTER   (30 * 60)
#define XRL_DIM_FACTOR  0.5

// 系统隐私点直径（pt）：SBRecordingIndicatorView 实测 5.7 × 5.7（iPhone 15 Pro Max 实测）。「大小 100%」= 这个值
#define XRL_PRIVACY_DOT_DIAMETER 5.7
