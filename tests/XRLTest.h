// 极简断言：失败时打印位置并计数，main 返回失败数
#pragma once
#import <Foundation/Foundation.h>

extern int gXRLFailures;
#define XRLExpect(cond, ...) do { if (!(cond)) { gXRLFailures++; \
    fprintf(stderr, "FAIL %s:%d  %s  %s\n", __FILE__, __LINE__, #cond, [[NSString stringWithFormat:@"" __VA_ARGS__] UTF8String]); } } while (0)
#define XRLExpectNear(a, b) XRLExpect(fabs((double)(a) - (double)(b)) < 1e-6, "%f vs %f", (double)(a), (double)(b))

void test_color(void);
void test_unread(void);
void test_cycle(void);
void test_arbiter(void);
void test_prefs(void);
void test_icon(void);
