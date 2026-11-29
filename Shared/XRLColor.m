#import "XRLColor.h"

BOOL XRLParseHex(NSString *hex, XRLRGB *out) {
    if (![hex isKindOfClass:[NSString class]]) return NO;
    NSString *s = [hex stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([s hasPrefix:@"#"]) s = [s substringFromIndex:1];
    if (s.length != 6) return NO;
    NSCharacterSet *nonHex = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet];
    if ([s rangeOfCharacterFromSet:nonHex].location != NSNotFound) return NO;
    unsigned int value = 0;
    [[NSScanner scannerWithString:s] scanHexInt:&value];
    if (out) {
        out->r = ((value >> 16) & 0xFF) / 255.0;
        out->g = ((value >> 8) & 0xFF) / 255.0;
        out->b = (value & 0xFF) / 255.0;
    }
    return YES;
}

static int XRLByte(double c) {
    long v = lround(MAX(0.0, MIN(1.0, c)) * 255.0);
    return (int)v;
}

NSString *XRLHexFromRGB(XRLRGB rgb) {
    return [NSString stringWithFormat:@"#%02X%02X%02X", XRLByte(rgb.r), XRLByte(rgb.g), XRLByte(rgb.b)];
}

XRLHSV XRLHSVFromRGB(XRLRGB c) {
    double maxv = MAX(c.r, MAX(c.g, c.b));
    double minv = MIN(c.r, MIN(c.g, c.b));
    double d = maxv - minv;
    XRLHSV out = {0, maxv > 0 ? d / maxv : 0, maxv};
    if (d <= 0) return out;
    double h;
    if (maxv == c.r)      h = fmod((c.g - c.b) / d, 6.0);
    else if (maxv == c.g) h = (c.b - c.r) / d + 2.0;
    else                  h = (c.r - c.g) / d + 4.0;
    h *= 60.0;
    if (h < 0) h += 360.0;
    out.h = h;
    return out;
}

static BOOL gXRLAllowAllColors;

void XRLSetAllowAllColors(BOOL allow) {
    gXRLAllowAllColors = allow;
}

BOOL XRLColorIsForbidden(XRLRGB rgb) {
    if (gXRLAllowAllColors) return NO;
    XRLHSV hsv = XRLHSVFromRGB(rgb);
    if (hsv.s <= 0.5 || hsv.v <= 0.5) return NO;
    if (hsv.h >= XRL_FORBID_ORANGE_MIN && hsv.h <= XRL_FORBID_ORANGE_MAX) return YES;
    if (hsv.h >= XRL_FORBID_GREEN_MIN && hsv.h <= XRL_FORBID_GREEN_MAX) return YES;
    return NO;
}

BOOL XRLHexIsForbidden(NSString *hex) {
    XRLRGB rgb;
    if (!XRLParseHex(hex, &rgb)) return YES;
    return XRLColorIsForbidden(rgb);
}

// 内置分类名单：只列常见 App，其余靠 App Store 分类自动归类（见 XRLPrefs -categories）
NSArray<NSString *> *XRLBuiltinAppsForCategory(XRLAppCategory category) {
    switch (category) {
        case XRLAppCategoryMessages:
            return @[@"com.apple.MobileSMS", @"com.tencent.xin", @"com.tencent.mqq", @"net.whatsapp.WhatsApp",
                     @"ph.telegra.Telegraph", @"org.whispersystems.signal", @"jp.naver.line", @"com.facebook.Messenger",
                     @"com.apple.mobilephone", @"com.apple.facetime"];
        case XRLAppCategorySocial:
            return @[@"com.burbn.instagram", @"com.atebits.Tweetie2", @"com.facebook.Facebook", @"com.sina.weibo",
                     @"com.xingin.discover", @"com.ss.iphone.ugc.Aweme", @"com.zhiliaoapp.musically",
                     @"com.reddit.Reddit", @"com.hammerandchisel.discord", @"com.tencent.qzone", @"com.zhihu.ios",
                     @"tv.danmaku.bilianime"];
        case XRLAppCategoryMail:
            return @[@"com.apple.mobilemail", @"com.google.Gmail", @"com.microsoft.Office.Outlook",
                     @"com.readdle.smartemail", @"com.tencent.qqmail", @"com.netease.mailmaster", @"ch.protonmail.protonmail"];
        default:
            return @[];
    }
}

static XRLRGB XRLRGBFromHSV(XRLHSV hsv) {
    double h = fmod(hsv.h, 360.0) / 60.0, s = hsv.s, v = hsv.v;
    if (h < 0) h += 6;
    int i = (int)floor(h);
    double f = h - i, p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f));
    switch (i % 6) {
        case 0: return (XRLRGB){v, t, p};
        case 1: return (XRLRGB){q, v, p};
        case 2: return (XRLRGB){p, v, t};
        case 3: return (XRLRGB){p, q, v};
        case 4: return (XRLRGB){t, p, v};
        default: return (XRLRGB){v, p, q};
    }
}

NSString *XRLDominantHexFromRGBA(const uint8_t *px, size_t width, size_t height, size_t bytesPerRow) {
    if (!px || !width || !height) return nil;
    enum { kBins = 36 };
    double weight[kBins] = {0}, sumR[kBins] = {0}, sumG[kBins] = {0}, sumB[kBins] = {0};
    size_t opaque = 0, vivid = 0;
    for (size_t y = 0; y < height; y++) {
        const uint8_t *row = px + y * bytesPerRow;
        for (size_t x = 0; x < width; x++) {
            const uint8_t *p = row + x * 4;
            if (p[3] < 128) continue;
            opaque++;
            double a = p[3] / 255.0;
            XRLRGB c = {MIN(1.0, p[0] / 255.0 / a), MIN(1.0, p[1] / 255.0 / a), MIN(1.0, p[2] / 255.0 / a)};
            XRLHSV hsv = XRLHSVFromRGB(c);
            if (hsv.s < 0.25 || hsv.v < 0.25) continue;   // 灰 / 黑 / 白
            vivid++;
            int bin = (int)(hsv.h / 10.0) % kBins;
            double w = hsv.s * hsv.v;
            weight[bin] += w;
            sumR[bin] += c.r * w; sumG[bin] += c.g * w; sumB[bin] += c.b * w;
        }
    }
    if (!opaque || (double)vivid / opaque < XRL_ICON_MIN_VIVID) return nil;
    int best = 0;
    double bestW = -1;
    for (int i = 0; i < kBins; i++) {
        double w = weight[(i + kBins - 1) % kBins] + weight[i] + weight[(i + 1) % kBins];
        if (w > bestW) { bestW = w; best = i; }
    }
    double W = 0, R = 0, G = 0, B = 0;
    for (int d = -1; d <= 1; d++) {
        int i = (best + d + kBins) % kBins;
        W += weight[i]; R += sumR[i]; G += sumG[i]; B += sumB[i];
    }
    if (W <= 0) return nil;
    XRLHSV hsv = XRLHSVFromRGB((XRLRGB){R / W, G / W, B / W});
    hsv.v = MAX(hsv.v, XRL_ICON_MIN_V);
    return XRLHexFromRGB(XRLRGBFromHSV(hsv));
}

NSString *XRLLampSafeHex(NSString *hex) {
    XRLRGB rgb;
    if (!XRLParseHex(hex, &rgb)) return nil;
    if (!XRLColorIsForbidden(rgb)) return XRLHexFromRGB(rgb);
    XRLHSV hsv = XRLHSVFromRGB(rgb);
    const double margin = 6.0;
    if (hsv.h >= XRL_FORBID_GREEN_MIN && hsv.h <= XRL_FORBID_GREEN_MAX) {
        double mid = (XRL_FORBID_GREEN_MIN + XRL_FORBID_GREEN_MAX) / 2;
        hsv.h = hsv.h < mid ? XRL_FORBID_GREEN_MIN - margin : XRL_FORBID_GREEN_MAX + margin;
    } else {
        double mid = (XRL_FORBID_ORANGE_MIN + XRL_FORBID_ORANGE_MAX) / 2;
        hsv.h = hsv.h < mid ? XRL_FORBID_ORANGE_MIN - margin : XRL_FORBID_ORANGE_MAX + margin;
    }
    return XRLHexFromRGB(XRLRGBFromHSV(hsv));
}

NSString *XRLSanitizedHex(id value, NSString *fallback) {
    XRLRGB rgb;
    if ([value isKindOfClass:[NSString class]] && XRLParseHex(value, &rgb) && !XRLColorIsForbidden(rgb)) return XRLHexFromRGB(rgb);
    return fallback;
}
