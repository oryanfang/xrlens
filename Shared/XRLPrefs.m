#import "XRLPrefs.h"
#import "XRLColor.h"

@interface XRLPrefs ()
@property (atomic, copy) NSDictionary *values;
@property (atomic, copy) NSArray<NSDictionary *> *cachedCategories;   // 跟 values 一起换，查颜色 / 归类时不再每次重新解析
- (void)xrl_setValues:(NSDictionary *)values;
@end

@implementation XRLPrefs

+ (instancetype)shared {
    static XRLPrefs *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [XRLPrefs new]; [instance xrl_setValues:@{}]; });
    return instance;
}

- (void)reload {
    CFStringRef domain = (__bridge CFStringRef)XRL_PREFS_DOMAIN;
    CFPreferencesAppSynchronize(domain);
    NSDictionary *values = nil;
    CFArrayRef keys = CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (keys) {
        values = (__bridge_transfer NSDictionary *)CFPreferencesCopyMultiple(keys, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFRelease(keys);
    }
    [self xrl_setValues:values];
}

- (void)setValuesForTesting:(NSDictionary *)values {
    [self xrl_setValues:values];
}

- (void)xrl_setValues:(NSDictionary *)values {
    self.values = values ?: @{};
    XRLSetAllowAllColors([self boolForKey:kXRLAllowAllColors fallback:NO]);   // 分类颜色的校验要用到，先设
    self.cachedCategories = [self xrl_buildCategories];
}

- (BOOL)boolForKey:(NSString *)key fallback:(BOOL)fallback {
    id v = self.values[key];
    return [v respondsToSelector:@selector(boolValue)] ? [v boolValue] : fallback;
}

- (double)doubleForKey:(NSString *)key fallback:(double)fallback min:(double)min max:(double)max {
    id v = self.values[key];
    double d = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : fallback;
    if (isnan(d)) d = fallback;
    return MAX(min, MIN(max, d));
}

- (NSInteger)integerForKey:(NSString *)key fallback:(NSInteger)fallback {
    id v = self.values[key];
    return [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : fallback;
}

- (NSString *)stringForKey:(NSString *)key {
    id v = self.values[key];
    return [v isKindOfClass:[NSString class]] ? v : nil;
}

- (NSArray *)arrayForKey:(NSString *)key {
    id v = self.values[key];
    return [v isKindOfClass:[NSArray class]] ? v : nil;
}

- (NSDictionary *)dictionaryForKey:(NSString *)key {
    id v = self.values[key];
    return [v isKindOfClass:[NSDictionary class]] ? v : nil;
}

- (id)objectForKey:(NSString *)key {
    return self.values[key];
}

- (BOOL)enabled {
    return [self boolForKey:kXRLEnabled fallback:YES];
}

// 内置分类：id、旧颜色键、默认色、App Store 分类号（6005 社交网络；6000 商务、6007 效率；6024 购物、6023 美食佳饮；
// 6016 娱乐、6011 音乐、6008 摄影与录像、6014 游戏）
static NSArray *XRLBuiltinCategories(void) {
    return @[@[@"messages", kXRLColorMessages, XRL_COLOR_MESSAGES, @[], @(XRLAppCategoryMessages)],
             @[@"social", kXRLColorSocial, XRL_COLOR_SOCIAL, @[@6005], @(XRLAppCategorySocial)],
             @[@"mail", kXRLColorMail, XRL_COLOR_MAIL, @[], @(XRLAppCategoryMail)],
             @[@"work", @"", @"#5E5CE6", @[@6000, @6007], @(-1)],
             @[@"shopping", @"", @"#FF375F", @[@6024, @6023], @(-1)],
             @[@"fun", @"", @"#FF6FD8", @[@6016, @6011, @6008, @6014], @(-1)]];
}

static NSArray *XRLStringArray(id v) {
    NSMutableArray *out = [NSMutableArray array];
    for (id x in [v isKindOfClass:[NSArray class]] ? v : @[]) if ([x isKindOfClass:[NSString class]]) [out addObject:x];
    return out;
}

- (NSArray<NSDictionary *> *)categories {
    return self.cachedCategories ?: @[];
}

- (NSArray<NSDictionary *> *)xrl_buildCategories {
    NSMutableDictionary *builtinGenres = [NSMutableDictionary dictionary];
    for (NSArray *b in XRLBuiltinCategories()) builtinGenres[b[0]] = b[3];
    NSMutableArray *out = [NSMutableArray array];
    NSArray *stored = [self arrayForKey:kXRLCategories];
    if (stored) {
        for (NSDictionary *c in stored) {
            if (![c isKindOfClass:[NSDictionary class]] || ![c[@"id"] isKindOfClass:[NSString class]]) continue;
            NSMutableDictionary *m = [NSMutableDictionary dictionary];
            m[@"id"] = c[@"id"];
            if ([c[@"name"] isKindOfClass:[NSString class]] && [c[@"name"] length]) m[@"name"] = c[@"name"];
            m[@"color"] = XRLSanitizedHex(c[@"color"], XRL_COLOR_OTHER);
            m[@"apps"] = XRLStringArray(c[@"apps"]);
            m[@"exclude"] = XRLStringArray(c[@"exclude"]);
            NSMutableArray *genres = [NSMutableArray array];
            id g = c[@"genres"] ?: builtinGenres[c[@"id"]];   // 旧数据没有 genres：内置分类补上默认的
            for (id x in [g isKindOfClass:[NSArray class]] ? g : @[]) if ([x isKindOfClass:[NSNumber class]]) [genres addObject:x];
            m[@"genres"] = genres;
            [out addObject:m];
        }
        return out;
    }
    // 还没自定义过：内置六类，前三类的颜色沿用旧的分类色设置
    for (NSArray *b in XRLBuiltinCategories()) {
        NSInteger legacy = [b[4] integerValue];
        NSString *key = b[1];
        [out addObject:@{@"id": b[0], @"color": XRLSanitizedHex(key.length ? [self stringForKey:key] : nil, b[2]),
                         @"apps": legacy >= 0 ? XRLBuiltinAppsForCategory(legacy) : @[], @"genres": b[3], @"exclude": @[]}];
    }
    return out;
}

- (NSDictionary *)xrl_categoryForBundle:(NSString *)bundleID automatic:(BOOL *)automatic {
    if (automatic) *automatic = NO;
    if (!bundleID) return nil;
    NSArray *cats = [self categories];
    for (NSDictionary *c in cats) if ([c[@"apps"] containsObject:bundleID]) return c;
    NSNumber *genre = self.genreProvider ? self.genreProvider(bundleID) : nil;
    if (!genre) return nil;
    for (NSDictionary *c in cats) {
        if ([c[@"genres"] containsObject:genre] && ![c[@"exclude"] containsObject:bundleID]) {
            if (automatic) *automatic = YES;
            return c;
        }
    }
    return nil;
}

- (NSString *)categoryIDForBundle:(NSString *)bundleID {
    return [self xrl_categoryForBundle:bundleID automatic:NULL][@"id"];
}

- (BOOL)categoryIsAutomaticForBundle:(NSString *)bundleID {
    BOOL automatic = NO;
    [self xrl_categoryForBundle:bundleID automatic:&automatic];
    return automatic;
}

- (NSString *)otherColor {
    return XRLSanitizedHex([self stringForKey:kXRLColorOther], XRL_COLOR_OTHER);
}

- (NSArray<NSString *> *)categoryPreviewColors {
    NSMutableArray *colors = [NSMutableArray array];
    for (NSDictionary *c in [self categories]) [colors addObject:c[@"color"]];
    [colors addObject:[self otherColor]];
    return colors;
}

- (BOOL)lampAllowedForBundle:(NSString *)bundleID {
    if (!bundleID.length) return NO;
    if (![self boolForKey:kXRLOnlyListed fallback:NO]) return YES;
    return [[self arrayForKey:kXRLListedApps] containsObject:bundleID];
}

- (NSString *)hexForBundle:(NSString *)bundleID {
    NSDictionary *appColors = [self dictionaryForKey:kXRLAppColors];
    // 单独设的颜色只在「按 App」时用；「按分类」就只看分类色，两种模式不混
    if ([self integerForKey:kXRLColorSource fallback:XRLColorSourceCategory] == XRLColorSourceIcon) {
        id own = bundleID ? appColors[bundleID] : nil;
        if (own && XRLSanitizedHex(own, nil)) return XRLSanitizedHex(own, nil);
        NSString *icon = self.iconColorProvider ? XRLLampSafeHex(self.iconColorProvider(bundleID)) : nil;
        if (icon) return icon;
    }
    return [self xrl_categoryForBundle:bundleID automatic:NULL][@"color"] ?: [self otherColor];
}

- (NSArray<NSString *> *)lampColorsForBundles:(NSArray<NSString *> *)bundles {
    NSMutableArray *colors = [NSMutableArray array];
    for (NSString *b in bundles) {
        if ([self lampAllowedForBundle:b]) [colors addObject:[self hexForBundle:b]];
    }
    return colors;
}

@end

void XRLWritePref(NSString *key, id value, BOOL notify) {
    CFStringRef domain = (__bridge CFStringRef)XRL_PREFS_DOMAIN;
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    if (notify) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(XRL_PREFS_CHANGED), NULL, NULL, YES);
    }
}
