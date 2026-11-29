// 设置页中 / 英文。原文写中文；en.lproj/Localizable.strings 是英文（make_plists.py 生成）。
// 关于页「语言」（prefsLanguage）：0 跟随系统（系统中文时选到空的 zh-Hans 表，查不到就用原文）/ 1 中文 / 2 English
#pragma once
#import <Foundation/Foundation.h>
#import <Preferences/PSSpecifier.h>
#import "XRLKeys.h"

extern NSInteger gXRLPrefsLanguage;   // -1 = 还没读（定义在 XRLRootListController.m）

static inline NSBundle *XRLPrefsBundle(void) {
    static NSBundle *bundle;
    if (!bundle) bundle = [NSBundle bundleForClass:NSClassFromString(@"XRLRootListController")];
    return bundle;
}

static inline NSInteger XRLCurrentPrefsLanguage(void) {
    if (gXRLPrefsLanguage < 0) {
        CFPropertyListRef v = CFPreferencesCopyAppValue((__bridge CFStringRef)kXRLPrefsLanguage, (__bridge CFStringRef)XRL_PREFS_DOMAIN);
        gXRLPrefsLanguage = (v && CFGetTypeID(v) == CFNumberGetTypeID()) ? [(__bridge NSNumber *)v integerValue] : 0;
        if (v) CFRelease(v);
    }
    return gXRLPrefsLanguage;
}

static inline NSString *XRLL(NSString *text) {
    if (!text.length) return text;
    switch (XRLCurrentPrefsLanguage()) {
        case 1: return text;
        case 2: {
            static NSDictionary *english;
            if (!english) {
                NSString *path = [XRLPrefsBundle() pathForResource:@"Localizable" ofType:@"strings" inDirectory:nil forLocalization:@"en"];
                english = [NSDictionary dictionaryWithContentsOfFile:path] ?: @{};
            }
            return english[text] ?: text;
        }
        default: return [XRLPrefsBundle() localizedStringForKey:text value:text table:@"Localizable"];
    }
}

// plist 读进来以后，把名字、组说明、选项标题换成当前语言
static inline void XRLLocalizeSpecifiers(NSArray<PSSpecifier *> *specifiers) {
    NSDictionary *(^map)(NSDictionary *) = ^NSDictionary *(NSDictionary *d) {
        NSMutableDictionary *m = [NSMutableDictionary dictionaryWithCapacity:d.count];
        [d enumerateKeysAndObjectsUsingBlock:^(id k, id v, BOOL *stop) { m[k] = [v isKindOfClass:[NSString class]] ? XRLL(v) : v; }];
        return m;
    };
    for (PSSpecifier *spec in specifiers) {
        if (spec.name.length) spec.name = XRLL(spec.name);
        for (NSString *key in @[@"footerText", @"staticTextMessage", @"label"]) {
            id v = [spec propertyForKey:key];
            if ([v isKindOfClass:[NSString class]]) [spec setProperty:XRLL(v) forKey:key];
        }
        if (spec.titleDictionary.count) spec.titleDictionary = map(spec.titleDictionary);
        if (spec.shortTitleDictionary.count) spec.shortTitleDictionary = map(spec.shortTitleDictionary);
    }
}
