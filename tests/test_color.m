#import "XRLTest.h"
#import "XRLColor.h"

void test_color(void) {
    XRLRGB c;
    XRLExpect(XRLParseHex(@"#FF9500", &c));
    XRLExpectNear(c.r, 1.0); XRLExpectNear(c.g, 0x95 / 255.0); XRLExpectNear(c.b, 0);
    XRLExpect(XRLParseHex(@"0a84ff", &c));
    XRLExpect([XRLHexFromRGB(c) isEqualToString:@"#0A84FF"]);
    XRLExpect(!XRLParseHex(@"#FFF", NULL));
    XRLExpect(!XRLParseHex(@"#GG0000", NULL));
    XRLExpect(!XRLParseHex((NSString *)@42, NULL));

    XRLParseHex(@"#FF9500", &c);
    XRLExpectNear(round(XRLHSVFromRGB(c).h), 35);

    // 系统隐私指示灯的颜色必须是禁色
    XRLExpect(XRLHexIsForbidden(@"#FF9500"), "系统橙");
    XRLExpect(XRLHexIsForbidden(@"#34C759"), "系统绿");
    XRLExpect(XRLHexIsForbidden(@"#30D158"), "系统绿（深色）");
    XRLExpect(XRLHexIsForbidden(@"#00FF00"), "纯绿");
    XRLExpect(XRLHexIsForbidden(@"#FFBF00"), "琥珀色");
    XRLExpect(XRLHexIsForbidden(@"#FFD60A"), "系统黄：在灯上和麦克风橙点混淆");
    XRLExpect(!XRLHexIsForbidden(@"#FF375F"), "系统粉可用");
    XRLExpect(!XRLHexIsForbidden(@"#FF3B30"), "系统红可用");
    XRLExpect(XRLHexIsForbidden(@"nope"), "无效也算禁");
    // 低饱和 / 暗的同色相不算（灰绿、深橙看不出是指示灯）
    XRLExpect(!XRLHexIsForbidden(@"#7F9F7F"), "灰绿");
    XRLExpect(!XRLHexIsForbidden(@"#603000"), "深棕");

    // 所有默认色都必须合法
    for (NSString *hex in @[XRL_COLOR_MESSAGES, XRL_COLOR_SOCIAL, XRL_COLOR_MAIL, XRL_COLOR_OTHER,
                            XRL_COLOR_CHARGING, XRL_COLOR_FULL, XRL_COLOR_LOWBAT])
        XRLExpect(!XRLHexIsForbidden(hex), "默认色 %@ 是禁色", hex);

    // 内置分类名单
    XRLExpect([XRLBuiltinAppsForCategory(XRLAppCategoryMessages) containsObject:@"com.apple.MobileSMS"]);
    XRLExpect([XRLBuiltinAppsForCategory(XRLAppCategoryMail) containsObject:@"com.apple.mobilemail"]);
    XRLExpect([XRLBuiltinAppsForCategory(XRLAppCategorySocial) containsObject:@"com.burbn.instagram"]);
    XRLExpect(XRLBuiltinAppsForCategory(XRLAppCategoryOther).count == 0);

    // 偏好里的颜色：有效且不是禁色才用，否则用 fallback
    XRLExpect([XRLSanitizedHex(@"#ff00ff", @"#112233") isEqualToString:@"#FF00FF"], "统一成大写");
    XRLExpect([XRLSanitizedHex(@"#FF9500", @"#112233") isEqualToString:@"#112233"], "禁色回退");
    XRLExpect([XRLSanitizedHex(@123, @"#112233") isEqualToString:@"#112233"], "非字符串回退");
    XRLExpect(XRLSanitizedHex(nil, nil) == nil);
}
