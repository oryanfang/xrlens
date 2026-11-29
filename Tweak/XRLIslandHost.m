#import "XRLIslandHost.h"
#import "XRLCommon.h"

static UIView *XRLFindView(UIView *v, NSString *cls) {
    if ([NSStringFromClass([v class]) isEqualToString:cls]) return v;
    for (UIView *s in v.subviews) {
        UIView *f = XRLFindView(s, cls);
        if (f) return f;
    }
    return nil;
}

static UIView *XRLFindInScene(NSString *sceneClass, NSString *viewClass) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]] || ![NSStringFromClass([scene class]) isEqualToString:sceneClass]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            UIView *f = XRLFindView(w, viewClass);
            if (f) return f;
        }
    }
    return nil;
}

// _UIPortalView（UIKit 私有）：方法列表真机确认过 initWithSourceView: / setMatchesPosition: / setMatchesTransform: /
// setMatchesAlpha: / setHidesSourceView: / setAllowsHitTesting:。
// 参数照系统隐私点的链路：灵动岛场景那层 matchesAlpha=1、Transform=0、Position=0；幕布场景那层三项全 0。
// （三项全开时平时看不到，只有点按灵动岛做动画时才出现）
static UIView *XRLMakePortal(UIView *source, BOOL matchesAlpha) {
    Class cls = NSClassFromString(@"_UIPortalView");
    SEL init = NSSelectorFromString(@"initWithSourceView:");
    if (!cls || ![cls instancesRespondToSelector:init]) return nil;
    UIView *p = ((id (*)(id, SEL, id))objc_msgSend)([cls alloc], init, source);
    NSDictionary<NSString *, NSNumber *> *flags = @{@"setMatchesPosition:": @NO, @"setMatchesTransform:": @NO, @"setMatchesAlpha:": @(matchesAlpha)};
    [flags enumerateKeysAndObjectsUsingBlock:^(NSString *setter, NSNumber *on, BOOL *stop) {
        SEL sel = NSSelectorFromString(setter);
        if ([p respondsToSelector:sel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(p, sel, on.boolValue);
    }];
    for (NSString *setter in @[@"setHidesSourceView:", @"setAllowsHitTesting:"]) {
        SEL sel = NSSelectorFromString(setter);
        if ([p respondsToSelector:sel]) ((void (*)(id, SEL, BOOL))objc_msgSend)(p, sel, NO);
    }
    p.userInteractionEnabled = NO;
    return p;
}

@implementation XRLIslandHost {
    UIView *_source;
    UIView *_portalA;
    UIView *_portalB;
    __weak UIView *_pill;
    __weak UIView *_curtain;
    BOOL _visible;
}

- (instancetype)init {
    if ((self = [super init])) {
        _lampView = [[XRLLampView alloc] initWithFrame:CGRectMake(0, 0, 16, 16)];
        _lampView.userInteractionEnabled = NO;
    }
    return self;
}

- (BOOL)xrl_chainIntact {
    UIView *pill = _pill, *curtain = _curtain;
    return pill && curtain && pill.window && curtain.window
        && _source.superview == pill.superview && _portalA.superview == pill.superview && _portalB.superview == curtain.superview;
}

- (BOOL)attach {
    if ([self xrl_chainIntact]) return YES;
    UIView *pill = XRLFindInScene(@"SBSystemApertureWindowScene", @"SBSystemApertureContainerView");
    UIView *curtain = XRLFindInScene(@"SBSystemApertureCurtainWindowScene", @"_SBSystemApertureMagiciansCurtainView");
    if (!pill.superview || !curtain.superview) {
        XRLDebugLog(@"island host: not ready pill=%p curtain=%p", pill, curtain);
        return NO;
    }
    [self xrl_removeViews];

    _source = [UIView new];
    _source.userInteractionEnabled = NO;
    _source.backgroundColor = UIColor.clearColor;
    [_source addSubview:_lampView];
    [pill.superview insertSubview:_source atIndex:0];

    _portalA = XRLMakePortal(_source, YES);
    _portalB = _portalA ? XRLMakePortal(_portalA, NO) : nil;
    if (!_portalA || !_portalB) {
        XRLDebugLog(@"island host: _UIPortalView unavailable");
        [self xrl_removeViews];
        return NO;
    }
    [pill.superview insertSubview:_portalA aboveSubview:pill];
    [curtain.superview insertSubview:_portalB aboveSubview:curtain];
    _pill = pill;
    _curtain = curtain;
    _portalA.hidden = _portalB.hidden = !_visible;
    XRLDebugLog(@"island host: attached (source+portalA in %@, portalB in %@)", NSStringFromClass([pill.superview class]),
                NSStringFromClass([curtain.superview class]));
    return YES;
}

- (void)layoutWithIsland:(CGRect)island dotCenter:(CGPoint)center {
    UIView *parent = _source.superview;
    if (!parent) return;
    id<UICoordinateSpace> screen = UIScreen.mainScreen.coordinateSpace;
    // 源、A、B 都是全屏、原点 (0,0)：三个坐标系重合，不依赖投影是否匹配位置（父视图都是全屏，原点在屏幕左上角）
    (void)island;
    _source.frame = parent.bounds;
    _portalA.frame = parent.bounds;
    _portalB.frame = _portalB.superview.bounds;
    CGPoint local = [_source convertPoint:center fromCoordinateSpace:screen];
    CGFloat box = ceil(MAX(_lampView.diameter * 2, 12));
    _lampView.frame = CGRectMake(round(local.x - box / 2), round(local.y - box / 2), box, box);
    // 按像素对齐后灯中心要回到 center（box 为偶数时 round 可能偏半个点）
    _lampView.center = local;
}

- (NSArray<UIWindowScene *> *)scenes {
    NSMutableArray *scenes = [NSMutableArray array];
    for (UIView *v in @[_source ?: (id)NSNull.null, _portalB ?: (id)NSNull.null]) {
        if (![v isKindOfClass:[UIView class]]) continue;
        UIWindowScene *s = ((UIView *)v).window.windowScene;
        if (s && ![scenes containsObject:s]) [scenes addObject:s];
    }
    return scenes;
}

- (void)setVisible:(BOOL)visible {
    _visible = visible;
    _portalA.hidden = !visible;
    _portalB.hidden = !visible;
    if (!visible) [_lampView stop];
}

- (void)xrl_removeViews {
    [_portalB removeFromSuperview];
    [_portalA removeFromSuperview];
    [_lampView removeFromSuperview];
    [_source removeFromSuperview];
    _portalA = _portalB = _source = nil;
    _pill = _curtain = nil;
}

#if XRL_DEBUG || XRL_PROBE
- (void)logChain:(NSString *)reason {
    XRLDebugLog(@"chain (%@):", reason);
    for (UIView *start in @[_portalA ?: (id)NSNull.null, _portalB ?: (id)NSNull.null]) {
        if ((id)start == NSNull.null) continue;
        for (UIView *v = start; v; v = v.superview) {
            XRLDebugLog(@"  %@%@ hidden=%d alpha=%.2f layer.hidden=%d layer.opacity=%.2f%@", v == start ? @"* " : @"  ", NSStringFromClass([v class]),
                        v.hidden, v.alpha, v.layer.hidden, v.layer.opacity,
                        [v isKindOfClass:[UIWindow class]] ? [NSString stringWithFormat:@" level=%.0f scene=%@", ((UIWindow *)v).windowLevel,
                                                              NSStringFromClass([((UIWindow *)v).windowScene class])] : @"");
        }
    }
    UIView *curtain = _curtain;
    XRLDebugLog(@"  curtain view hidden=%d alpha=%.2f siblings=%@", curtain.hidden, curtain.alpha,
                [[curtain.superview.subviews valueForKey:@"class"] description]);
}
#endif

- (void)teardown {
    [_lampView stop];
    [self xrl_removeViews];
    XRLDebugLog(@"island host: torn down");
}

@end
