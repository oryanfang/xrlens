// Tweak 各模块共用的运行时小工具（设置页不引用）
#pragma once
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "XRLPrefs.h"
#import "XRLDebug.h"

// 按名字取类，结果缓存在调用处
#define XRLClass(name) ({ static Class _xrl_cls; if (!_xrl_cls) _xrl_cls = objc_getClass(name); _xrl_cls; })

// 类存在且所有实例方法都存在才返回 YES。私有类 / 方法只在检查通过时才装 hook，
// 系统里名字变了也只是功能不生效，不会让 SpringBoard 崩
static inline BOOL XRLResponds(const char *className, NSArray<NSString *> *selectors) {
    Class cls = objc_getClass(className);
    if (!cls) return NO;
    for (NSString *sel in selectors) {
        if (![cls instancesRespondToSelector:NSSelectorFromString(sel)]) return NO;
    }
    return YES;
}

static inline BOOL XRLClassResponds(const char *className, NSArray<NSString *> *selectors) {
    Class cls = objc_getClass(className);
    if (!cls) return NO;
    for (NSString *sel in selectors) {
        if (![cls respondsToSelector:NSSelectorFromString(sel)]) return NO;
    }
    return YES;
}

// 无参、返回对象的方法：没有就返回 nil
static inline id XRLSafeCall(id obj, NSString *selName) {
    SEL sel = NSSelectorFromString(selName);
    if (!obj || ![obj respondsToSelector:sel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, sel);
}

// 无参、返回 BOOL 的方法：没有就返回 fallback
static inline BOOL XRLSafeBool(id obj, NSString *selName, BOOL fallback) {
    SEL sel = NSSelectorFromString(selName);
    if (!obj || ![obj respondsToSelector:sel]) return fallback;
    return ((BOOL (*)(id, SEL))objc_msgSend)(obj, sel);
}
