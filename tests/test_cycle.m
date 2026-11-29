#import "XRLTest.h"
#import "XRLCyclePlan.h"

void test_cycle(void) {
    XRLExpect([XRLCyclePlan planWithColors:@[] mode:XRLLampModeBreathe period:3 brightness:1] == nil);

    // 呼吸，单色
    XRLCyclePlan *p = [XRLCyclePlan planWithColors:@[@"#0A84FF"] mode:XRLLampModeBreathe period:3 brightness:0.8];
    XRLExpectNear(p.duration, 3);
    XRLExpect(p.opacityAnimated && !p.opacityDiscrete && !p.colorAnimated);
    XRLExpect(p.opacityValues.count == 3 && p.opacityKeyTimes.count == 3);
    XRLExpectNear(p.opacityValues[0].doubleValue, 0.8 * XRL_BREATHE_FLOOR);
    XRLExpectNear(p.opacityValues[1].doubleValue, 0.8);
    XRLExpectNear(p.opacityKeyTimes[1].doubleValue, 0.5);

    // 呼吸，三色：每色一个周期，颜色在最暗时切换
    p = [XRLCyclePlan planWithColors:@[@"#111111", @"#222222", @"#333333"] mode:XRLLampModeBreathe period:2 brightness:1];
    XRLExpectNear(p.duration, 6);
    XRLExpect(p.colorAnimated);
    XRLExpect(p.colorKeyTimes.count == 4);
    XRLExpect(p.opacityValues.count == 7 && p.opacityKeyTimes.count == 7);
    for (NSUInteger i = 0; i < 3; i++) {
        double t = p.colorKeyTimes[i].doubleValue;
        NSUInteger idx = [p.opacityKeyTimes indexOfObject:@(t)];
        XRLExpect(idx != NSNotFound, "切色时刻 %f 要落在透明度关键帧上", t);
        if (idx != NSNotFound) XRLExpectNear(p.opacityValues[idx].doubleValue, XRL_BREATHE_FLOOR);
    }
    XRLExpectNear(p.opacityKeyTimes.lastObject.doubleValue, 1);
    // keyTimes 单调递增
    for (NSUInteger i = 1; i < p.opacityKeyTimes.count; i++)
        XRLExpect(p.opacityKeyTimes[i].doubleValue > p.opacityKeyTimes[i - 1].doubleValue);

    // 闪烁：离散方波，keyTimes 比 values 多一个
    p = [XRLCyclePlan planWithColors:@[@"#111111", @"#222222"] mode:XRLLampModeBlink period:3 brightness:1];
    XRLExpect(p.opacityDiscrete);
    XRLExpect(p.opacityKeyTimes.count == p.opacityValues.count + 1);
    XRLExpectNear(p.opacityKeyTimes[1].doubleValue, XRL_BLINK_ON / 2);

    // 常亮：没有透明度动画，多色时仍轮换颜色
    p = [XRLCyclePlan planWithColors:@[@"#111111"] mode:XRLLampModeSteady period:3 brightness:0.5];
    XRLExpect(!p.opacityAnimated && !p.colorAnimated);
    XRLExpectNear(p.staticOpacity, 0.5);
    p = [XRLCyclePlan planWithColors:@[@"#111111", @"#222222"] mode:XRLLampModeSteady period:3 brightness:0.5];
    XRLExpect(!p.opacityAnimated && p.colorAnimated);

    // 钳制
    p = [XRLCyclePlan planWithColors:@[@"#111111"] mode:(XRLLampMode)99 period:100 brightness:0];
    XRLExpect(p.mode == XRLLampModeBreathe);
    XRLExpectNear(p.period, XRL_PERIOD_MAX);
    XRLExpectNear(p.brightness, XRL_BRIGHTNESS_MIN);
    p = [XRLCyclePlan planWithColors:@[@"#111111"] mode:XRLLampModeBreathe period:NAN brightness:NAN];
    XRLExpectNear(p.period, XRL_PERIOD_DEFAULT);
}
