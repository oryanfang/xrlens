#import "XRLIconColor.h"
#import "XRLColor.h"
#import "XRLPrefs.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>

// +[UIImage _applicationIconImageForBundleIdentifier:format:scale:]：UIKit 私有方法，SpringBoard 和设置页里都能用。
// 拿不到就返回 nil（颜色来源退回分类色），不会崩
static UIImage *XRLAppIcon(NSString *bundleID) {
    SEL sel = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    if (![UIImage respondsToSelector:sel]) return nil;
    return ((UIImage *(*)(id, SEL, id, int, CGFloat))objc_msgSend)(UIImage.class, sel, bundleID, 2, 1.0);
}

// 算过的颜色存在这个小文件里（{bundleID: [App 版本, "#RRGGBB" 或 ""]}），注销后直接读，不再读图标、不再算。
// App 更新（版本号变了）才重算。只有 SpringBoard 写，设置页只读（读不到就自己算一份放内存）
#define XRL_ICON_CACHE_FILE @"/var/mobile/Library/Caches/com.xyrith.xrlens.iconcolors.plist"

static NSString *XRLAppVersion(NSString *bundleID) {
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    SEL make = NSSelectorFromString(@"applicationProxyForIdentifier:");
    if (![proxyClass respondsToSelector:make]) return @"";
    id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyClass, make, bundleID);
    SEL ver = NSSelectorFromString(@"bundleVersion");
    id v = [proxy respondsToSelector:ver] ? ((id (*)(id, SEL))objc_msgSend)(proxy, ver) : nil;
    return [v isKindOfClass:[NSString class]] ? v : @"";
}

static NSString *XRLComputeIconHex(NSString *bundleID) {
    UIImage *icon = XRLAppIcon(bundleID);
    if (!icon.CGImage) return nil;
    enum { n = 24 };   // 缩小到 24 × 24 再统计：够准，也快
    uint8_t buf[n * n * 4];
    memset(buf, 0, sizeof buf);
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(buf, n, n, 8, n * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, n, n), icon.CGImage);
    CGContextRelease(ctx);
    return XRLDominantHexFromRGBA(buf, n, n, n * 4);
}

static NSMutableDictionary<NSString *, NSArray *> *gXRLIconEntries;   // 文件内容（第一次用时读一次）
static NSMutableSet<NSString *> *gXRLIconChecked;                     // 这次开机已经核对过版本的 App
static BOOL gXRLIconSavePending;

static void XRLSaveIconCacheSoon(void) {
    if (gXRLIconSavePending || ![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    gXRLIconSavePending = YES;
    // 合并几秒内的变化（注销后系统会一口气重新 post 现存通知）再写一次
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        gXRLIconSavePending = NO;
        NSDictionary *snapshot = [gXRLIconEntries copy];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ [snapshot writeToFile:XRL_ICON_CACHE_FILE atomically:YES]; });
    });
}

NSString *XRLIconHexForBundle(NSString *bundleID) {
    if (!bundleID.length) return nil;
    if (!gXRLIconEntries) {
        NSDictionary *file = [NSDictionary dictionaryWithContentsOfFile:XRL_ICON_CACHE_FILE];
        gXRLIconEntries = [file isKindOfClass:[NSDictionary class]] ? [file mutableCopy] : [NSMutableDictionary dictionary];
        gXRLIconChecked = [NSMutableSet set];
    }
    NSArray *entry = gXRLIconEntries[bundleID];
    BOOL valid = [entry isKindOfClass:[NSArray class]] && entry.count == 2 && [entry[1] isKindOfClass:[NSString class]];
    if (valid && [gXRLIconChecked containsObject:bundleID]) {
        NSString *hex = entry[1];
        return hex.length ? hex : nil;
    }
    // 这次开机第一次用到这个 App：版本没变就直接用文件里的
    NSString *version = XRLAppVersion(bundleID);
    [gXRLIconChecked addObject:bundleID];
    if (valid && [entry[0] isEqual:version]) {
        NSString *hex = entry[1];
        return hex.length ? hex : nil;
    }
    NSString *hex = XRLComputeIconHex(bundleID);
    gXRLIconEntries[bundleID] = @[version, hex ?: @""];
    XRLSaveIconCacheSoon();
#if XRL_DEBUG
    NSLog(@"[xrlens] icon color computed %@ (v%@) → %@", bundleID, version, hex ?: @"none");
#endif
    return hex;
}

#if XRL_DEBUG
NSString *XRLIconDebugInfo(NSString *bundleID) {
    UIImage *icon = XRLAppIcon(bundleID);
    if (!icon.CGImage) return @"no icon";
    enum { n = 24 };
    uint8_t buf[n * n * 4];
    memset(buf, 0, sizeof buf);
    CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGContextRef ctx = CGBitmapContextCreate(buf, n, n, 8, n * 4, cs, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    CGContextDrawImage(ctx, CGRectMake(0, 0, n, n), icon.CGImage);
    CGContextRelease(ctx);
    int opaque = 0, vivid = 0;
    NSMutableString *sample = [NSMutableString string];
    for (int i = 0; i < n * n; i++) {
        uint8_t *p = buf + i * 4;
        if (p[3] < 128) continue;
        opaque++;
        double a = p[3] / 255.0;
        XRLHSV h = XRLHSVFromRGB((XRLRGB){MIN(1.0, p[0] / 255.0 / a), MIN(1.0, p[1] / 255.0 / a), MIN(1.0, p[2] / 255.0 / a)});
        if (h.s >= 0.25 && h.v >= 0.25) vivid++;
        if (i == n * n / 2 + n / 2 || i == n * 3 + 3) [sample appendFormat:@" px%d=%02X%02X%02X", i, p[0], p[1], p[2]];
    }
    return [NSString stringWithFormat:@"icon %.0fx%.0f@%.0f opaque=%d vivid=%d%@", icon.size.width, icon.size.height, icon.scale, opaque, vivid, sample];
}
#endif

// App Store 分类号（LSApplicationProxy 的 genreID，取不到再看 iTunesMetadata.genreIdentifier）。系统 App 没有 → nil。结果缓存
NSNumber *XRLAppStoreGenreForBundle(NSString *bundleID) {
    static NSMutableDictionary *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    @synchronized (cache) {
        id hit = cache[bundleID];
        if (hit) return hit == NSNull.null ? nil : hit;
    }
    NSNumber *genre = nil;
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    SEL make = NSSelectorFromString(@"applicationProxyForIdentifier:");
    if (bundleID && [proxyClass respondsToSelector:make]) {
        id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyClass, make, bundleID);
        SEL gid = NSSelectorFromString(@"genreID"), meta = NSSelectorFromString(@"iTunesMetadata"), gident = NSSelectorFromString(@"genreIdentifier");
        id v = [proxy respondsToSelector:gid] ? ((id (*)(id, SEL))objc_msgSend)(proxy, gid) : nil;
        if ([v isKindOfClass:[NSNumber class]] && [v integerValue] > 0) genre = v;
        if (!genre && [proxy respondsToSelector:meta]) {
            id m = ((id (*)(id, SEL))objc_msgSend)(proxy, meta);
            if ([m respondsToSelector:gident]) {
                unsigned long long g = ((unsigned long long (*)(id, SEL))objc_msgSend)(m, gident);
                if (g > 0) genre = @(g);
            }
        }
    }
    @synchronized (cache) { cache[bundleID ?: @""] = genre ?: NSNull.null; }
    return genre;
}

// 两个进程加载时都把取色函数、App Store 分类交给 XRLPrefs
__attribute__((constructor)) static void XRLIconColorInit(void) {
    [XRLPrefs shared].genreProvider = ^NSNumber *(NSString *bundleID) { return XRLAppStoreGenreForBundle(bundleID); };
    [XRLPrefs shared].iconColorProvider = ^NSString *(NSString *bundleID) {
        if (!NSThread.isMainThread) return nil;   // 只在主线程取（缓存不加锁）
        return XRLIconHexForBundle(bundleID);
    };
}
