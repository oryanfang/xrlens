// App 显示名（设置页用）。LSApplicationProxy 是私有类：有就用，没有或取不到就显示 bundleID，不会崩
#pragma once
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import "XRLKeys.h"
#import "XRLLocalize.h"

static inline NSString *XRLAppName(NSString *bundleID) {
    if ([bundleID isEqualToString:XRL_TEST_BUNDLE] || [bundleID isEqualToString:@"com.xyrith.xrlens.fake"]) return XRLL(@"测试");   // .fake = 调试版假未读
    static NSMutableDictionary *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    if (cache[bundleID]) return cache[bundleID];
    NSString *name = nil;
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    SEL make = NSSelectorFromString(@"applicationProxyForIdentifier:");
    SEL nameSel = NSSelectorFromString(@"localizedName");
    if (proxyClass && [proxyClass respondsToSelector:make]) {
        id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyClass, make, bundleID);
        if ([proxy respondsToSelector:nameSel]) {
            id n = ((id (*)(id, SEL))objc_msgSend)(proxy, nameSel);
            if ([n isKindOfClass:[NSString class]] && [n length]) name = n;
        }
    }
    cache[bundleID] = name ?: bundleID;
    return cache[bundleID];
}

// 手机上能在主屏幕看到的 App（用户装的 + 系统自带的，去掉隐藏的）。LSApplicationWorkspace 是私有类，取不到就返回空
static inline NSArray<NSString *> *XRLInstalledApps(void) {
    Class wsClass = NSClassFromString(@"LSApplicationWorkspace");
    SEL def = NSSelectorFromString(@"defaultWorkspace"), all = NSSelectorFromString(@"allInstalledApplications");
    if (![wsClass respondsToSelector:def]) return @[];
    id ws = ((id (*)(id, SEL))objc_msgSend)(wsClass, def);
    if (![ws respondsToSelector:all]) return @[];
    NSArray *proxies = ((id (*)(id, SEL))objc_msgSend)(ws, all);
    NSMutableArray *out = [NSMutableArray array];
    SEL bid = NSSelectorFromString(@"bundleIdentifier"), tags = NSSelectorFromString(@"appTags"), type = NSSelectorFromString(@"applicationType");
    for (id proxy in proxies) {
        if (![proxy respondsToSelector:bid]) continue;
        NSString *b = ((id (*)(id, SEL))objc_msgSend)(proxy, bid);
        if (![b isKindOfClass:[NSString class]] || !b.length) continue;
        NSArray *t = [proxy respondsToSelector:tags] ? ((id (*)(id, SEL))objc_msgSend)(proxy, tags) : nil;
        if ([t isKindOfClass:[NSArray class]] && [t containsObject:@"hidden"]) continue;
        NSString *ty = [proxy respondsToSelector:type] ? ((id (*)(id, SEL))objc_msgSend)(proxy, type) : nil;
        if ([ty isKindOfClass:[NSString class]] && ![ty isEqualToString:@"User"] && ![ty isEqualToString:@"System"]) continue;
        [out addObject:b];
    }
    return out;
}

// 主屏幕小图标（私有：format 0 = 29pt 设置页尺寸），带缓存
static inline UIImage *XRLSmallAppIcon(NSString *bundleID) {
    static NSCache *cache;
    if (!cache) cache = [NSCache new];
    UIImage *img = bundleID ? [cache objectForKey:bundleID] : nil;
    if (img || !bundleID) return img;
    SEL sel = NSSelectorFromString(@"_applicationIconImageForBundleIdentifier:format:scale:");
    if (![UIImage respondsToSelector:sel]) return nil;
    img = ((UIImage *(*)(id, SEL, id, int, CGFloat))objc_msgSend)(UIImage.class, sel, bundleID, 0, UIScreen.mainScreen.scale);
    if (img) [cache setObject:img forKey:bundleID];
    return img;
}

// 设置页列 App 用：收到过通知的（seen，不含 xrlens 自己的测试 bundle）+ 手机上其余的（others），各自按名字排
static inline void XRLOrderedApps(NSArray *seenApps, NSArray *extra, NSArray **outSeen, NSArray **outOthers) {
    NSMutableOrderedSet *seen = [NSMutableOrderedSet orderedSet];
    for (id b in seenApps) if ([b isKindOfClass:[NSString class]] && ![b hasPrefix:@"com.xyrith.xrlens."]) [seen addObject:b];
    for (id b in extra) if ([b isKindOfClass:[NSString class]]) [seen addObject:b];
    NSMutableOrderedSet *others = [NSMutableOrderedSet orderedSetWithArray:XRLInstalledApps()];
    [others minusOrderedSet:seen];
    NSComparator byName = ^NSComparisonResult(NSString *a, NSString *b) { return [XRLAppName(a) localizedStandardCompare:XRLAppName(b)]; };
    if (outSeen) *outSeen = [seen.array sortedArrayUsingComparator:byName];
    if (outOthers) *outOthers = [others.array sortedArrayUsingComparator:byName];
}
