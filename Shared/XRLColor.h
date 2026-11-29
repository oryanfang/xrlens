// 颜色：hex 解析、HSV 换算、禁色判定、默认颜色表。纯 Foundation，设置页和 Tweak 共用同一套判定。
#pragma once
#import <Foundation/Foundation.h>

typedef struct {
    double r, g, b;   // 0–1
} XRLRGB;

typedef struct {
    double h;         // 0–360
    double s, v;      // 0–1
} XRLHSV;

typedef NS_ENUM(NSInteger, XRLAppCategory) {
    XRLAppCategoryMessages = 0,
    XRLAppCategorySocial   = 1,
    XRLAppCategoryMail     = 2,
    XRLAppCategoryOther    = 3,
};

// 默认颜色（全部通过禁色检查，见 tests/test_color.m）
#define XRL_COLOR_MESSAGES  @"#0A84FF"   // 蓝
#define XRL_COLOR_SOCIAL    @"#BF5AF2"   // 紫
#define XRL_COLOR_MAIL      @"#FFFFFF"   // 白
#define XRL_COLOR_OTHER     @"#64D2FF"   // 青
#define XRL_COLOR_CHARGING  @"#FF375F"   // 粉（琥珀、系统黄 #FFD60A 在灯上都和系统麦克风橙点太像）
#define XRL_COLOR_FULL      @"#FFFFFF"   // 白（绿色和系统摄像头绿点冲突）
#define XRL_COLOR_LOWBAT    @"#FF3B30"   // 红

// "#RRGGBB" 或 "RRGGBB"（大小写都行）→ RGB。格式不对返回 NO
BOOL XRLParseHex(NSString *hex, XRLRGB *out);
NSString *XRLHexFromRGB(XRLRGB rgb);

XRLHSV XRLHSVFromRGB(XRLRGB rgb);

// 禁色：和系统隐私指示灯（摄像头绿点 / 麦克风橙点）容易混淆的颜色。
// 饱和度 > 0.5 且亮度 > 0.5 时，色相落在橙带或绿带内即为禁色（带宽按真机截图对比定的）
#define XRL_FORBID_ORANGE_MIN  15.0   // 黄 / 琥珀也算：#FFD60A 在灯上和麦克风橙点容易混淆
#define XRL_FORBID_ORANGE_MAX  60.0
#define XRL_FORBID_GREEN_MIN   105.0
#define XRL_FORBID_GREEN_MAX   165.0
BOOL XRLColorIsForbidden(XRLRGB rgb);
// 「允许所有颜色」（关于页）：打开后 XRLColorIsForbidden 一律返回 NO。XRLPrefs -reload 时自动设置
void XRLSetAllowAllColors(BOOL allow);
BOOL XRLHexIsForbidden(NSString *hex);   // 解析失败也算禁（不能用）

// 内置分类里的 App（用户第一次自定义分类前的默认名单）
NSArray<NSString *> *XRLBuiltinAppsForCategory(XRLAppCategory category);

// 图标主色（「颜色来源：按 App 图标」）。px 是 RGBA8 预乘 alpha 的位图。
// 跳过透明、接近黑 / 白 / 灰的像素，按色相分 36 格（按饱和度 × 亮度加权）取最多的一格及左右邻格的平均色。
// 鲜艳像素不到不透明像素的 XRL_ICON_MIN_VIVID 时返回 nil（单色图标，交给分类色）。结果亮度提到至少 XRL_ICON_MIN_V，适合在黑底上发光
#define XRL_ICON_MIN_VIVID  0.03   // 0.06 时 Reddit（白色 Snoo + 少量橙）取不到
#define XRL_ICON_MIN_V      0.85
NSString *XRLDominantHexFromRGBA(const uint8_t *px, size_t width, size_t height, size_t bytesPerRow);

// 自动取的颜色落在禁色里时，把色相推到最近的可用边缘外一点（例如微信绿 → 青绿），尽量保留原来的感觉。
// 「允许所有颜色」打开时原样返回
NSString *XRLLampSafeHex(NSString *hex);

// 解析一个偏好里的颜色：有效且不是禁色就用它，否则用 fallback
NSString *XRLSanitizedHex(id value, NSString *fallback);
