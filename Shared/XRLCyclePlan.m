#import "XRLCyclePlan.h"

@interface XRLCyclePlan ()
@property (nonatomic) XRLLampMode mode;
@property (nonatomic) double period, duration, brightness, staticOpacity;
@property (nonatomic) BOOL opacityAnimated, opacityDiscrete, colorAnimated;
@property (nonatomic, copy) NSArray<NSNumber *> *opacityValues, *opacityKeyTimes, *colorKeyTimes;
@property (nonatomic, copy) NSArray<NSString *> *colors;
@end

@implementation XRLCyclePlan

+ (instancetype)planWithColors:(NSArray<NSString *> *)hexColors mode:(XRLLampMode)mode period:(double)period brightness:(double)brightness {
    if (!hexColors.count) return nil;
    if (isnan(period)) period = XRL_PERIOD_DEFAULT;
    if (isnan(brightness)) brightness = XRL_BRIGHTNESS_DEFAULT;
    period = MAX(XRL_PERIOD_MIN, MIN(XRL_PERIOD_MAX, period));
    brightness = MAX(XRL_BRIGHTNESS_MIN, MIN(XRL_BRIGHTNESS_MAX, brightness));
    if (mode != XRLLampModeBlink && mode != XRLLampModeSteady) mode = XRLLampModeBreathe;

    NSUInteger n = hexColors.count;
    XRLCyclePlan *p = [XRLCyclePlan new];
    p.mode = mode;
    p.period = period;
    p.duration = period * n;
    p.brightness = brightness;
    p.colors = hexColors;
    p.staticOpacity = brightness;

    // 颜色：每个周期起点切一次
    p.colorAnimated = n > 1;
    NSMutableArray *colorTimes = [NSMutableArray arrayWithCapacity:n + 1];
    for (NSUInteger i = 0; i <= n; i++) [colorTimes addObject:@((double)i / n)];
    p.colorKeyTimes = colorTimes;

    double low = brightness * XRL_BREATHE_FLOOR;
    NSMutableArray *values = [NSMutableArray array], *times = [NSMutableArray array];
    switch (mode) {
        case XRLLampModeBreathe:
            // 每周期：最暗 → 最亮（半周期）→ 下一周期起点又是最暗
            p.opacityAnimated = YES;
            for (NSUInteger i = 0; i < n; i++) {
                [values addObject:@(low)];        [times addObject:@((double)i / n)];
                [values addObject:@(brightness)]; [times addObject:@((i + 0.5) / n)];
            }
            [values addObject:@(low)]; [times addObject:@1.0];
            break;
        case XRLLampModeBlink:
            // 方波：每周期前 XRL_BLINK_ON 亮，其余灭
            p.opacityAnimated = YES;
            p.opacityDiscrete = YES;
            for (NSUInteger i = 0; i < n; i++) {
                [values addObject:@(brightness)]; [times addObject:@((double)i / n)];
                [values addObject:@(low)];        [times addObject:@((i + XRL_BLINK_ON) / n)];
            }
            [times addObject:@1.0];
            break;
        case XRLLampModeSteady:
            p.opacityAnimated = NO;
            break;
    }
    p.opacityValues = values;
    p.opacityKeyTimes = times;
    return p;
}

@end
