#import "XRLTest.h"
#import "XRLColor.h"
#import "XRLPrefs.h"

// 造一张 size × size 的 RGBA 图：背景色 bg，中间 inner × inner 的方块是 fg（都不透明）
static NSData *XRLMakeIcon(size_t size, uint32_t bg, uint32_t fg, size_t inner) {
    NSMutableData *d = [NSMutableData dataWithLength:size * size * 4];
    uint8_t *p = d.mutableBytes;
    size_t lo = (size - inner) / 2, hi = lo + inner;
    for (size_t y = 0; y < size; y++) for (size_t x = 0; x < size; x++) {
        uint32_t c = (x >= lo && x < hi && y >= lo && y < hi) ? fg : bg;
        uint8_t *q = p + (y * size + x) * 4;
        q[0] = (c >> 16) & 0xFF; q[1] = (c >> 8) & 0xFF; q[2] = c & 0xFF; q[3] = 0xFF;
    }
    return d;
}

static double XRLHueOf(NSString *hex) {
    XRLRGB c; XRLParseHex(hex, &c);
    return XRLHSVFromRGB(c).h;
}

void test_icon(void) {
    XRLSetAllowAllColors(NO);
    // 白底蓝标（QQ 一类）→ 蓝
    NSData *icon = XRLMakeIcon(24, 0xFFFFFF, 0x1E90FF, 12);
    NSString *hex = XRLDominantHexFromRGBA(icon.bytes, 24, 24, 24 * 4);
    XRLExpect(hex && fabs(XRLHueOf(hex) - XRLHueOf(@"#1E90FF")) < 6, "%@", hex);
    // 满底红色（网易云一类）→ 红，亮度被提到至少 0.85
    icon = XRLMakeIcon(24, 0xC20C0C, 0xFFFFFF, 8);
    hex = XRLDominantHexFromRGBA(icon.bytes, 24, 24, 24 * 4);
    XRLRGB c; XRLParseHex(hex, &c);
    XRLExpect(hex && (XRLHueOf(hex) < 10 || XRLHueOf(hex) > 350) && XRLHSVFromRGB(c).v >= 0.84, "%@", hex);
    // 全灰（设置一类）→ 取不到
    icon = XRLMakeIcon(24, 0x8E8E93, 0x3A3A3C, 12);
    XRLExpect(XRLDominantHexFromRGBA(icon.bytes, 24, 24, 24 * 4) == nil, "单色图标交给分类色");
    // 透明图标 → 取不到
    NSMutableData *clear = [NSMutableData dataWithLength:16 * 16 * 4];
    XRLExpect(XRLDominantHexFromRGBA(clear.bytes, 16, 16, 64) == nil);

    // 微信绿 → 推出绿色禁区（变青绿），允许所有颜色时原样
    NSString *wechat = XRLDominantHexFromRGBA(XRLMakeIcon(24, 0x07C160, 0xFFFFFF, 10).bytes, 24, 24, 96);
    XRLExpect(XRLHexIsForbidden(wechat), "微信绿本身是禁色 %@", wechat);
    NSString *safe = XRLLampSafeHex(wechat);
    XRLExpect(safe && !XRLHexIsForbidden(safe) && XRLHueOf(safe) > XRL_FORBID_GREEN_MAX, "推成青绿 %@", safe);
    XRLExpect(!XRLHexIsForbidden(XRLLampSafeHex(@"#FF9500")), "橙色也推开");
    XRLExpect([XRLLampSafeHex(@"#0A84FF") isEqualToString:@"#0A84FF"], "非禁色不动");
    XRLExpect(XRLLampSafeHex(nil) == nil);

    // 解析顺序：单独设的 > 图标主色 > 分类色
    XRLPrefs *p = [XRLPrefs new];
    p.iconColorProvider = ^NSString *(NSString *b) { return [b isEqualToString:@"a.gray"] ? nil : @"#1E90FF"; };
    [p setValuesForTesting:@{kXRLColorSource: @(XRLColorSourceIcon), kXRLAppColors: @{@"a.own": @"#FF00FF"}}];
    XRLExpect([[p hexForBundle:@"a.own"] isEqualToString:@"#FF00FF"], "单独设的优先");
    XRLExpect([[p hexForBundle:@"a.icon"] isEqualToString:@"#1E90FF"], "图标主色");
    XRLExpect([[p hexForBundle:@"a.gray"] isEqualToString:XRL_COLOR_OTHER], "取不到 → 分类色");
    [p setValuesForTesting:@{}];
    XRLExpect([[p hexForBundle:@"a.icon"] isEqualToString:XRL_COLOR_OTHER], "默认按分类，不用图标");
    [p setValuesForTesting:@{kXRLAppColors: @{@"a.own": @"#FF00FF"}}];
    XRLExpect([[p hexForBundle:@"a.own"] isEqualToString:XRL_COLOR_OTHER], "按分类时不用单独设的颜色");
}
