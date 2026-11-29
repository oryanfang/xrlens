#import "XRLTest.h"
#import "XRLPrefs.h"
#import "XRLColor.h"

void test_prefs(void) {
    XRLPrefs *p = [XRLPrefs new];

    // 默认：全部 App 都亮，颜色走分类默认色
    [p setValuesForTesting:@{}];
    XRLExpect([p lampAllowedForBundle:@"com.tencent.xin"]);
    XRLExpect(![p lampAllowedForBundle:@""]);
    NSArray *colors = [p lampColorsForBundles:@[@"com.apple.MobileSMS", @"com.apple.mobilemail"]];
    XRLExpect([colors isEqualToArray:(@[XRL_COLOR_MESSAGES, XRL_COLOR_MAIL])], "%@", colors);
    XRLExpect([p lampColorsForBundles:@[]].count == 0);

    // 按 App 时：App 单独颜色 > 用户改过的分类色 > 分类默认色；禁色跳过（这里没有图标来源）
    [p setValuesForTesting:@{kXRLColorSource: @(XRLColorSourceIcon), kXRLAppColors: @{@"a.one": @"#FF00FF", @"a.two": @"#00FF00"},
                             kXRLColorOther: @"#112233"}];
    colors = [p lampColorsForBundles:@[@"a.one", @"a.two", @"a.three"]];
    XRLExpect([colors isEqualToArray:(@[@"#FF00FF", @"#112233", @"#112233"])], "%@", colors);

    // 自定义分类：按顺序匹配，没归类的用「其他」；无效颜色回退
    [p setValuesForTesting:@{kXRLCategories: @[@{@"id": @"x", @"color": @"#AA00FF", @"apps": @[@"a.one", @"com.apple.MobileSMS"]},
                                               @{@"id": @"y", @"color": @"nope", @"apps": @[@"a.one", @"a.two"]}],
                             kXRLColorOther: @"#112233"}];
    XRLExpect([[p hexForBundle:@"a.one"] isEqualToString:@"#AA00FF"], "先匹配到的分类");
    XRLExpect([[p hexForBundle:@"com.apple.MobileSMS"] isEqualToString:@"#AA00FF"], "自定义后不再用内置名单");
    XRLExpect([[p hexForBundle:@"a.two"] isEqualToString:XRL_COLOR_OTHER], "无效颜色回退");
    XRLExpect([[p hexForBundle:@"com.apple.mobilemail"] isEqualToString:@"#112233"], "没归类 → 其他");
    [p setValuesForTesting:@{kXRLCategories: @[]}];
    XRLExpect([[p hexForBundle:@"com.apple.MobileSMS"] isEqualToString:XRL_COLOR_OTHER], "分类全删了 → 都是其他");
    [p setValuesForTesting:@{kXRLColorMessages: @"#5E5CE6"}];
    XRLExpect([[p hexForBundle:@"com.tencent.xin"] isEqualToString:@"#5E5CE6"], "没自定义时内置分类沿用旧颜色");
    XRLExpect([p categoryPreviewColors].count == 7, "内置六类 + 其他");

    // App Store 分类：名单优先，其次按分类号；exclude 的不算
    p.genreProvider = ^NSNumber *(NSString *b) { return [b hasPrefix:@"shop."] ? @6024 : ([b hasPrefix:@"sns."] ? @6005 : nil); };
    [p setValuesForTesting:@{}];
    XRLExpect([[p categoryIDForBundle:@"shop.a"] isEqualToString:@"shopping"]);
    XRLExpect([p categoryIsAutomaticForBundle:@"shop.a"]);
    XRLExpect([[p categoryIDForBundle:@"com.tencent.xin"] isEqualToString:@"messages"], "名单里的不看 App Store 分类");
    XRLExpect(![p categoryIsAutomaticForBundle:@"com.tencent.xin"]);
    XRLExpect([[p categoryIDForBundle:@"sns.b"] isEqualToString:@"social"]);
    XRLExpect([p categoryIDForBundle:@"x.y"] == nil, "没分类号 → 其他");
    [p setValuesForTesting:@{kXRLCategories: @[@{@"id": @"shopping", @"color": @"#FF375F", @"exclude": @[@"shop.a"]}]}];
    XRLExpect([p categoryIDForBundle:@"shop.a"] == nil, "移出去的不再自动归回");
    XRLExpect([[p categoryIDForBundle:@"shop.b"] isEqualToString:@"shopping"], "旧数据没有 genres 时补上内置的");
    p.genreProvider = nil;

    // 只对名单里的 App 亮灯
    [p setValuesForTesting:@{kXRLOnlyListed: @YES, kXRLListedApps: @[@"a.two"]}];
    XRLExpect(![p lampAllowedForBundle:@"a.one"]);
    XRLExpect([p lampAllowedForBundle:@"a.two"]);
    XRLExpect(([p lampColorsForBundles:@[@"a.one", @"a.two"]].count == 1));
    [p setValuesForTesting:@{kXRLOnlyListed: @YES}];
    XRLExpect([p lampColorsForBundles:@[@"a.one"]].count == 0, "名单为空 = 都不亮");

    // 允许所有颜色：禁色也能用
    [p setValuesForTesting:@{kXRLColorSource: @(XRLColorSourceIcon), kXRLAppColors: @{@"a.one": @"#00FF00"}, kXRLAllowAllColors: @YES}];
    XRLExpect(([[p lampColorsForBundles:@[@"a.one"]] isEqualToArray:@[@"#00FF00"]]), "允许后绿色可用");
    XRLExpect(!XRLHexIsForbidden(@"#FF9500"));
    XRLExpect(XRLHexIsForbidden(@"nope"), "无效的仍然不能用");
    [p setValuesForTesting:@{}];
    XRLExpect(XRLHexIsForbidden(@"#FF9500"), "关掉后恢复拦截");
}
