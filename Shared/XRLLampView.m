#import "XRLLampView.h"
#import "XRLColor.h"
#import <QuartzCore/QuartzCore.h>

static NSString *const kXRLAnimKey = @"xrl.cycle";

UIColor *XRLUIColorFromHex(NSString *hex) {
    XRLRGB rgb;
    if (!XRLParseHex(hex, &rgb)) return UIColor.whiteColor;
    return [UIColor colorWithRed:rgb.r green:rgb.g blue:rgb.b alpha:1];
}

static BOOL XRLPlansEqual(XRLCyclePlan *a, XRLCyclePlan *b) {
    if (a == b) return YES;
    if (!a || !b) return NO;
    return a.mode == b.mode && a.period == b.period && a.brightness == b.brightness && [a.colors isEqualToArray:b.colors];
}

@implementation XRLLampView {
    CALayer *_dot;
    XRLCyclePlan *_plan;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = UIColor.clearColor;
        _diameter = XRL_PRIVACY_DOT_DIAMETER;
        _dot = [CALayer layer];
        _dot.opacity = 0;
        [self.layer addSublayer:_dot];
    }
    return self;
}

- (XRLCyclePlan *)currentPlan {
    return _plan;
}

- (void)setDiameter:(CGFloat)diameter {
    _diameter = MAX(1, diameter);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect b = self.bounds;
    _dot.bounds = CGRectMake(0, 0, _diameter, _diameter);
    _dot.position = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    _dot.cornerRadius = _diameter / 2;
    [CATransaction commit];
}

- (void)stop {
    [_dot removeAllAnimations];
    _plan = nil;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _dot.opacity = 0;
    [CATransaction commit];
}

// 持续动画会让 ProMotion 一直保持高刷新率；呼吸这种慢变化 20 帧左右就够了
static void XRLLimitFrameRate(CAAnimation *anim) {
    if (@available(iOS 15.0, *)) {
        anim.preferredFrameRateRange = CAFrameRateRangeMake(10, 30, 20);
    }
}

- (void)applyPlan:(XRLCyclePlan *)plan {
    if (XRLPlansEqual(plan, _plan)) return;
    [_dot removeAllAnimations];
    _plan = plan;
    if (!plan) {
        [self stop];
        return;
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _dot.backgroundColor = XRLUIColorFromHex(plan.colors.firstObject).CGColor;
    // 模型层的值 = 动画起点，动画被系统移除时也不会闪一下全亮
    _dot.opacity = plan.opacityAnimated ? plan.opacityValues.firstObject.floatValue : (float)plan.staticOpacity;
    [CATransaction commit];

    NSMutableArray<CAAnimation *> *anims = [NSMutableArray array];
    if (plan.opacityAnimated) {
        CAKeyframeAnimation *o = [CAKeyframeAnimation animationWithKeyPath:@"opacity"];
        o.values = plan.opacityValues;
        o.keyTimes = plan.opacityKeyTimes;
        if (plan.opacityDiscrete) {
            o.calculationMode = kCAAnimationDiscrete;
        } else {
            NSMutableArray *fns = [NSMutableArray array];
            CAMediaTimingFunction *ease = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
            for (NSUInteger i = 1; i < plan.opacityValues.count; i++) [fns addObject:ease];
            o.timingFunctions = fns;
        }
        [anims addObject:o];
    }
    if (plan.colorAnimated) {
        CAKeyframeAnimation *c = [CAKeyframeAnimation animationWithKeyPath:@"backgroundColor"];
        NSMutableArray *values = [NSMutableArray array];
        for (NSString *hex in plan.colors) [values addObject:(id)XRLUIColorFromHex(hex).CGColor];
        c.values = values;
        c.keyTimes = plan.colorKeyTimes;
        c.calculationMode = kCAAnimationDiscrete;
        [anims addObject:c];
    }
    if (!anims.count) return;   // 常亮单色：不需要动画

    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = anims;
    group.duration = plan.duration;
    group.repeatCount = HUGE_VALF;
    group.removedOnCompletion = NO;   // App 切后台时系统不要把动画摘掉
    // 呼吸从最亮处开始：新通知一到就看得见，从 AOD 的常亮切回来时也不会先暗一下
    if (plan.mode == XRLLampModeBreathe) group.timeOffset = plan.period / 2;
    for (CAAnimation *a in anims) a.duration = plan.duration;
    XRLLimitFrameRate(group);
    [_dot addAnimation:group forKey:kXRLAnimKey];
}

@end
