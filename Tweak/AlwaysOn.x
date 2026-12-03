// 熄屏显示（测试版）：用户没开全天候显示时，有未读就在 SpringBoard 内部临时打开全天候显示（每秒约 1 次刷新的省电模式），
// 并把锁屏的时钟 / 日期藏起来，熄屏后屏幕上只剩灯。没有未读就恢复成普通熄屏（屏幕断电）。
// 不改用户的真实设置：只 hook SpringBoard 进程里读设置的地方（真机验证过）。
// - SBAlwaysOnDefaults -enableAlwaysOn / -showWallpaperInAlwaysOn / -showNotificationsInAlwaysOn：SpringBoard 读的设置
// - SBBacklightPlatformProvider -_updateAlwaysOnEnabled：重新读设置并通知背光状态机
// - CSProminentDisplayViewController：锁屏时钟 + 日期
#import <os/lock.h>
#import "XRLCommon.h"
#import "XRLLampController.h"

@class SBAlwaysOnDefaults, SBBacklightPlatformProvider, CSProminentDisplayViewController;

static __weak id gXRLPlatformProvider;
static __weak id gXRLStateMachine;

static int XRLIvarBool(id obj, const char *name) {
    if (!obj) return -1;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return -1;
    return *((BOOL *)((uint8_t *)(__bridge void *)obj + ivar_getOffset(iv))) ? 1 : 0;
}

#if XRL_DEBUG
static void XRLLogStateMachine(NSString *why) {
    id m = gXRLStateMachine;
    XRLDebugLog(@"dark lamp [%@]: resolved=%d byPlatform=%d afterInit=%d disabledByAssertion=%d suppressed=%d", why,
                XRLIvarBool(m, "_lock_alwaysOnEnabledResolved"), XRLIvarBool(m, "_lock_alwaysOnEnabledByPlatform"),
                XRLIvarBool(m, "_lock_alwaysOnEnabledAfterInitialization"), XRLIvarBool(m, "_lock_alwaysOnDisabledByAssertion"),
                XRLIvarBool(m, "_lock_alwaysOnSuppressed"));
}
#endif
static NSHashTable *gXRLClockControllers;
static NSHashTable *gXRLHomePills;   // 全天候显示专用的底部白条（CSAlwaysOnHomeAffordancePillView）
static const void *kXRLPillWantsHidden = &kXRLPillWantsHidden;   // 系统自己想要的 hidden 值
static BOOL gXRLClockHidden;
static BOOL gXRLPassThrough;   // 重读时临时返回用户的真实设置，制造一次「关 → 开」变化



static BOOL XRLDarkLampForcing(void) {
    return !gXRLPassThrough && [XRLLampController shared].darkLampWanted;
}

// 灵动岛里的锁：锁屏元素 SAUIElementView 里装着 SBUIProudLockIconView，屏幕上看到的是它的 portal（真机视图层级）。
// 熄屏呼吸时整个元素藏掉（连同下面的描边）；只还原我们藏的那些
static NSHashTable *gXRLHiddenLockElements;

static BOOL XRLViewContainsClass(UIView *v, Class cls, int depth) {
    if (!cls || depth > 6) return NO;
    if ([v isKindOfClass:cls]) return YES;
    for (UIView *s in v.subviews) if (XRLViewContainsClass(s, cls, depth + 1)) return YES;
    return NO;
}

static void XRLCollectLockElements(UIView *v, Class element, Class lock, NSMutableArray *out, int depth) {
    if (depth > 14) return;
    if ([v isKindOfClass:element]) {
        if (XRLViewContainsClass(v, lock, 0)) [out addObject:v];
        return;
    }
    for (UIView *s in v.subviews) XRLCollectLockElements(s, element, lock, out, depth + 1);
}

// 灵动岛描边：_SBAdaptiveKeyLineBackdropView 和它旁边同样大小（比灵动岛大一圈）的纯 UIView（alpha 0.35，就是那圈灰线），真机视图层级。
// 只认「纯 UIView、没有子视图、frame 相同且不为空」的兄弟：刚加进窗口时 frame 可能还是 0，那时不配对，免得把同为 0 的内容层一起藏了
static NSArray<UIView *> *XRLKeylineGroup(UIView *keyline) {
    NSMutableArray *group = [NSMutableArray arrayWithObject:keyline];
    CGRect f = keyline.frame;
    if (CGRectIsEmpty(f)) return group;
    for (UIView *sib in keyline.superview.subviews) {
        if (sib != keyline && sib.class == [UIView class] && sib.subviews.count == 0 && CGRectEqualToRect(sib.frame, f)) [group addObject:sib];
    }
    return group;
}

static void XRLCollectKeylines(UIView *v, Class keyline, NSMutableArray *out, int depth) {
    if (depth > 14) return;
    if ([v isKindOfClass:keyline]) {
        [out addObjectsFromArray:XRLKeylineGroup(v)];
        return;
    }
    for (UIView *s in v.subviews) XRLCollectKeylines(s, keyline, out, depth + 1);
}

static void XRLSetIslandLockHidden(BOOL hide) {
    if (!hide) {
        for (UIView *v in gXRLHiddenLockElements.allObjects) v.hidden = NO;
        [gXRLHiddenLockElements removeAllObjects];
        return;
    }
    Class element = objc_getClass("SAUIElementView"), lock = objc_getClass("SBUIProudLockIconView");
    Class keyline = objc_getClass("_SBAdaptiveKeyLineBackdropView");
    NSMutableArray *found = [NSMutableArray array];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]] || ![NSStringFromClass(scene.class) isEqualToString:@"SBSystemApertureWindowScene"]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (element && lock) XRLCollectLockElements(w, element, lock, found, 0);
            if (keyline) XRLCollectKeylines(w, keyline, found, 0);
        }
    }
    for (UIView *v in found) {
        if (v.hidden) continue;   // 本来就藏着的不归我们管
        v.hidden = YES;
        [gXRLHiddenLockElements addObject:v];
    }
    XRLDebugLog(@"dark lamp: island lock + keyline hidden (%lu views)", (unsigned long)gXRLHiddenLockElements.count);
#if XRL_DEBUG
    for (UIView *v in gXRLHiddenLockElements.allObjects)
        XRLDebugLog(@"  hidden %@ %@ alpha=%.2f in %@ subviews=%lu", NSStringFromClass(v.class), NSStringFromCGRect(v.frame), v.alpha, NSStringFromClass(v.superview.class), (unsigned long)v.subviews.count);
#endif
}

static void XRLSetClockHidden(BOOL hide) {
    if (hide == gXRLClockHidden) return;
    gXRLClockHidden = hide;
    for (UIViewController *vc in gXRLClockControllers.allObjects) {
        if (vc.isViewLoaded) vc.view.hidden = hide;
    }
    XRLSetIslandLockHidden(hide);   // 之后才冒出来的（手动锁屏时 🔒 晚约 1.4 s）由 XRLIslandLockGuard 当场藏
    // 白条：藏的时候强制藏，恢复时还原系统要的值（-setHidden: 的 hook 记着）
    for (UIView *pill in gXRLHomePills.allObjects) pill.hidden = [objc_getAssociatedObject(pill, kXRLPillWantsHidden) boolValue];
    XRLDebugLog(@"dark lamp: clock %@ (%lu views)", hide ? @"hidden" : @"shown", (unsigned long)gXRLClockControllers.count);
}

// 平时：只在强制的全天候显示里藏。切换时由 XRLBacklightWillChange 提前处理
static void XRLApplyClockHidden(void) {
    XRLLampController *c = [XRLLampController shared];
    // 熄屏时撤掉强制（未读没了 / 呼吸结束断电）：屏幕还黑着就一直藏着，下次亮屏（will 1）再恢复。
    // 断电有淡出动画，这时还原会让时钟和锁在第 8 秒左右闪一下（真机）
    if (!c.darkLampWanted) { if (!c.inAlwaysOn && c.screenOnForAlwaysOn) XRLSetClockHidden(NO); }
    else if (c.inAlwaysOn) XRLSetClockHidden(YES);
}

// 让背光重读设置。背光状态机（BLSHBacklightStateMachine）只在设置「变化」时把
// byPlatform（设置）和 afterInit（注销后过一阵才变 1）合成 resolved；值没变就不会重算（真机验证）。
// 所以强制时：状态机还没算成「开」，就先按真实设置读一次（关），再按强制值读一次（开），人为制造一次变化。同步完成
static void XRLRefreshAlwaysOn(NSString *why) {
    id provider = gXRLPlatformProvider;
    SEL sel = NSSelectorFromString(@"_updateAlwaysOnEnabled");
    if (![provider respondsToSelector:sel]) {
        XRLDebugLog(@"dark lamp: no platform provider yet (%@)", why);
        return;
    }
    if ([XRLLampController shared].darkLampWanted) {
        if (XRLIvarBool(gXRLStateMachine, "_lock_alwaysOnEnabledResolved") == 1) return;   // 已经是开的
        gXRLPassThrough = YES;
        ((void (*)(id, SEL))objc_msgSend)(provider, sel);
        gXRLPassThrough = NO;
    }
    ((void (*)(id, SEL))objc_msgSend)(provider, sel);
    XRLDebugLog(@"dark lamp: always-on re-evaluated (%@), resolved=%d", why, XRLIvarBool(gXRLStateMachine, "_lock_alwaysOnEnabledResolved"));
}

%group XRLAlwaysOnDefaults
%hook SBAlwaysOnDefaults
- (BOOL)enableAlwaysOn {
    BOOL r = %orig;
    [[XRLLampController shared] setUserAlwaysOnEnabled:r];
    return r || XRLDarkLampForcing();
}
- (BOOL)showWallpaperInAlwaysOn {
    return XRLDarkLampForcing() ? NO : %orig;
}
- (BOOL)showNotificationsInAlwaysOn {
    return XRLDarkLampForcing() ? NO : %orig;
}
%end
%end

%group XRLAlwaysOnProvider
%hook SBBacklightPlatformProvider
- (void)_updateAlwaysOnEnabled {
    gXRLPlatformProvider = self;
    %orig;
}
- (BOOL)isAlwaysOnEnabled {
    gXRLPlatformProvider = self;
    return %orig;
}
%end
%end

%group XRLAlwaysOnMachine
%hook BLSHBacklightStateMachine
- (BOOL)isAlwaysOnEnabled {
    gXRLStateMachine = self;
    return %orig;
}
%end
%end

// 低电量模式：系统挂一张「禁用全天候显示」断言（explanation: Low Power Mode），经
// BLSHDisableAlwaysOnAttributeHandler 调状态机 -setAlwaysOnDisabledByAssertion:YES，熄屏就进 4（真机）。
// 用户开了「低电量模式下也显示」且要亮灯时放行，但只在「当前所有禁用断言都是低电量」时；有别的原因就照系统的来。
// 断言的增删和 setter 都在系统自己的队列上，这里的状态用锁保护；要不要亮灯用主线程写下的镜像值，不碰 XRLLampController
static NSString *const kXRLLowPowerExplanation = @"Low Power Mode";
static os_unfair_lock gXRLDisableLock = OS_UNFAIR_LOCK_INIT;
static NSCountedSet *gXRLDisableReasons;   // 当前有效的禁用断言的 explanation
static BOOL gXRLDisabledReal;              // 系统真正要的值
static BOOL gXRLDisableKnown;              // 拦到过 setter，才有资格重推
static volatile BOOL gXRLWantedMirror;     // darkLampWanted 的镜像（主线程写）

static BOOL XRLLowPowerOnly(void) {
    os_unfair_lock_lock(&gXRLDisableLock);
    BOOL only = gXRLDisableReasons.count > 0;
    for (NSString *r in gXRLDisableReasons) if (![r isEqualToString:kXRLLowPowerExplanation]) { only = NO; break; }
    os_unfair_lock_unlock(&gXRLDisableLock);
    return only;
}
static void XRLPushDisabledByAssertion(void) {
    id m = gXRLStateMachine;
    SEL sel = NSSelectorFromString(@"setAlwaysOnDisabledByAssertion:");
    if (!gXRLDisableKnown || ![m respondsToSelector:sel]) return;
    ((void (*)(id, SEL, BOOL))objc_msgSend)(m, sel, gXRLDisabledReal);   // 经过下面的 hook 过滤
}
static void XRLNoteDisableReason(id assertion, BOOL add) {
    id e = XRLSafeCall(assertion, @"explanation");
    NSString *why = [e isKindOfClass:[NSString class]] ? e : @"(unknown)";
    BOOL before = XRLLowPowerOnly();
    os_unfair_lock_lock(&gXRLDisableLock);
    if (add) [gXRLDisableReasons addObject:why]; else [gXRLDisableReasons removeObject:why];
    os_unfair_lock_unlock(&gXRLDisableLock);
    BOOL after = XRLLowPowerOnly();
    XRLDebugLog(@"dark lamp: disable-AOD %@ (%@), lowPowerOnly=%d", add ? @"+" : @"-", why, after);
    // 低电量期间又多了别的原因（或别的原因走了、只剩低电量）：系统不会再调 setter，我们自己重推一次
    if (before != after) dispatch_async(dispatch_get_main_queue(), ^{ XRLPushDisabledByAssertion(); });
}

%group XRLAlwaysOnLowPower
%hook BLSHBacklightStateMachine
- (void)setAlwaysOnDisabledByAssertion:(BOOL)disabled {
    gXRLStateMachine = self;
    gXRLDisableKnown = YES;
    gXRLDisabledReal = disabled;
    BOOL pass = disabled && !(gXRLWantedMirror && XRLLowPowerOnly());   // wanted 已含「低电量模式下也显示」开关
    XRLDebugLog(@"dark lamp: disabledByAssertion %d -> %d%@", disabled, pass, pass != disabled ? @" (low power override)" : @"");
    %orig(pass);
}
%end
// 每张禁用断言来去都经过这里（父类 BLSHLocalAssertionAttributeHandler 的方法）；先记账再 %orig，
// 这样第一张来时 %orig 里调到的 setter 已经看得到它
%hook BLSHDisableAlwaysOnAttributeHandler
- (void)activateAttributes:(id)attributes fromAssertion:(id)assertion forService:(id)service {
    XRLNoteDisableReason(assertion, YES);
    %orig;
}
- (void)deactivateAttributes:(id)attributes fromAssertion:(id)assertion forService:(id)service {
    XRLNoteDisableReason(assertion, NO);
    %orig;
}
%end
%end

#if XRL_DEBUG
%group XRLAlwaysOnDiag
%hook BLSHBacklightStateMachine
- (void)platformProvider:(id)provider didChangeAlwaysOnSetting:(BOOL)enabled {
    gXRLStateMachine = self;
    static BOOL dumped;
    if (!dumped) {
        dumped = YES;
        unsigned n = 0;
        Ivar *ivars = class_copyIvarList(object_getClass(self), &n);
        NSMutableArray *names = [NSMutableArray array];
        for (unsigned i = 0; i < n; i++) [names addObject:[NSString stringWithFormat:@"%s %s", ivar_getName(ivars[i]), ivar_getTypeEncoding(ivars[i])]];
        free(ivars);
        XRLDebugLog(@"dark lamp: stateMachine ivars: %@", [names componentsJoinedByString:@" | "]);
    }
    XRLDebugLog(@"dark lamp: stateMachine got didChangeAlwaysOnSetting:%d", enabled);
    %orig;
    XRLLogStateMachine(@"after setting");
}
%end
%end


#endif

// 熄屏呼吸常驻：SBFAlwaysOnLiveRenderingAssertion 自己带 10 秒倒计时（_startAutoInvalidationTimer），
// 到点就失效，之后再申请的也不再出帧（真机日志）。熄屏呼吸不是「8 秒」时，跳过我们自己那张断言的倒计时，
// 由 XRLLampController 在到时间 / 亮屏时主动 invalidate
static BOOL XRLIsOurLiveAssertion(id a) {
    return [[a valueForKey:@"reason"] isEqual:@"xrlens lamp"];
}

%group XRLLiveRendering
%hook SBFAlwaysOnLiveRenderingAssertion
- (void)_startAutoInvalidationTimer {
    if (XRLIsOurLiveAssertion(self) && [XRLLampController shared].liveRenderingUnlimited) {
        XRLDebugLog(@"live rendering: skip auto-invalidation for %@", self);
        return;
    }
    %orig;
}
%end
// 第二道：申请 BLS 断言时 SBF 会加 BLSTimeoutDurationAttribute（10 秒），到点系统以「timeout duration expired」
// 取消（真机日志）。只对我们自己那张去掉它；系统自己的申请不动
%hook SBFAlwaysOnLiveRenderingBLSAssertionProvider
- (id)acquireWithExplanation:(id)explanation attributes:(NSArray *)attributes {
    if ([explanation isEqual:@"xrlens lamp"] && [XRLLampController shared].liveRenderingUnlimited) {
        Class timeout = objc_getClass("BLSTimeoutDurationAttribute");
        NSIndexSet *keep = [attributes indexesOfObjectsPassingTest:^BOOL(id x, NSUInteger i, BOOL *stop) { return !timeout || ![x isKindOfClass:timeout]; }];
        XRLDebugLog(@"live rendering: drop %lu timeout attribute(s)", (unsigned long)(attributes.count - keep.count));
        attributes = [attributes objectsAtIndexes:keep];
    }
    return %orig(explanation, attributes);
}
%end

// 第三道：手机静止一阵后，系统的「智能小憩」（BLSHSuppressionEvent reason: SmartPowerNap）把全天候显示整个关掉，
// 熄屏后约 4～10 秒屏幕全黑（真机日志）。熄屏呼吸不是「8 秒」且有未读时，把这类压制事件拦下；扣放、口袋等其他原因照常
typedef void (^XRLSuppressionHandler)(id event);

// 只认「无返回值、一个对象参数」的 block：签名形如 v16@?0@"BLSHSuppressionEvent"8。
// 不用 NSMethodSignature 解析（带类名的扩展签名会让它抛异常，真机崩过一次），用正则比对字符串
static BOOL XRLBlockTakesOneObject(id block) {
    struct XRLBlock { void *isa; int flags; int reserved; void *invoke; struct { unsigned long r, size; void *copy, *dispose; const char *sig; } *desc; };
    struct XRLBlock *b = (__bridge struct XRLBlock *)block;
    if (!b || !b->desc || !(b->flags & (1 << 30))) return NO;   // 没有签名
    const char *sig = (b->flags & (1 << 25)) ? b->desc->sig : (const char *)b->desc->copy;   // 没有 copy/dispose 时签名占 copy 的位置
    if (!sig) return NO;
    NSString *str = [NSString stringWithUTF8String:sig];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^v\\d+@\\?0@(\"[^\"]*\")?\\d+$" options:0 error:nil];
    BOOL ok = str && [re numberOfMatchesInString:str options:0 range:NSMakeRange(0, str.length)] == 1;
    XRLDebugLog(@"suppression: handler signature %@ -> %d", str, ok);
    return ok;
}

%hook BLSHBacklightOSInterfaceProvider
- (void)startSuppressionServiceWithHandler:(id)handler {
    if (!handler || !XRLBlockTakesOneObject(handler)) {
        XRLDebugLog(@"suppression: handler shape unknown, not wrapped");
        %orig;
        return;
    }
    XRLSuppressionHandler orig = [handler copy];
    %orig(^(id event) {
        NSString *d = [event description];
        XRLLampController *c = [XRLLampController shared];
        if ([d containsString:@"type: Suppress;"] && [d containsString:@"SmartPowerNap"] && c.darkLampWanted && c.liveRenderingUnlimited) {
            XRLDebugLog(@"suppression: ignored %@", d);
            return;
        }
        XRLDebugLog(@"suppression: %@", d);
        orig(event);
    });
}
%end
%end

#if XRL_DEBUG
%group XRLLiveRenderingDiag
%hook SBFAlwaysOnLiveRenderingAssertion
- (id)initWithReason:(id)reason timeout:(double)timeout invalidationHandler:(id)handler {
    XRLDebugLog(@"live rendering: init reason=%@ timeout=%.1f", reason, timeout);
    return %orig;
}
%end
%hook SBFAlwaysOnLiveRenderingAssertionManager
- (void)_releaseLiveRenderingAssertionWithReason:(id)reason {
    XRLDebugLog(@"live rendering: manager release BLS (%@)", reason);
    if ([reason containsString:@"Off"]) {
        id m = gXRLStateMachine, os = nil;
        Ivar iv = m ? class_getInstanceVariable(object_getClass(m), "_osInterfaceProvider") : NULL;
        if (iv) os = object_getIvar(m, iv);
        id ev = [os respondsToSelector:NSSelectorFromString(@"lastSuppressionEvent")] ? [os valueForKey:@"lastSuppressionEvent"] : nil;
        XRLDebugLog(@"live rendering: Off -> suppressed=%d lastSuppressionEvent=%@ transitioning=%@", XRLIvarBool(m, "_lock_alwaysOnSuppressed"), ev,
                    m ? object_getIvar(m, class_getInstanceVariable(object_getClass(m), "_lock_transitioningEvent")) : nil);
    }
    %orig;
}
- (void)_acquireLiveRenderingAssertionProxy:(id)proxy { XRLDebugLog(@"live rendering: manager acquire proxy %@", proxy); %orig; }
- (void)_releaseLiveRenderingAssertionProxy:(id)proxy { XRLDebugLog(@"live rendering: manager release proxy %@", proxy); %orig; }
- (void)assertion:(id)a didCancelWithError:(id)e { XRLDebugLog(@"live rendering: BLS cancelled %@", e); %orig; }
- (void)assertion:(id)a didFailToAcquireWithError:(id)e { XRLDebugLog(@"live rendering: BLS failed %@", e); %orig; }
%end
%end
#endif

%group XRLAlwaysOnPill
// 熄屏后屏幕上只该剩灯：全天候显示有自己的白条，和平时的 Home 指示条不是同一个视图，
// 别的插件去掉手势条也管不到它
%hook CSAlwaysOnHomeAffordancePillView
- (void)didMoveToWindow {
    %orig;
    [gXRLHomePills addObject:self];
    ((UIView *)self).hidden = [objc_getAssociatedObject(self, kXRLPillWantsHidden) boolValue];
}
- (void)setHidden:(BOOL)hidden {
    objc_setAssociatedObject(self, kXRLPillWantsHidden, @(hidden), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig(hidden || gXRLClockHidden);
}
%end
%end

%group XRLIslandLockGuard
// 熄屏期间 🔒 和描边一冒出来就藏，不等补扫（补扫会让锁先闪一下再消失）
static void XRLGuardHide(UIView *v) {
    if (!v || v.hidden || [gXRLHiddenLockElements containsObject:v]) return;
    XRLDebugLog(@"  guard hide %@ %@", NSStringFromClass(v.class), NSStringFromCGRect(v.frame));
    v.hidden = YES;
    [gXRLHiddenLockElements addObject:v];
}
%hook SBUIProudLockIconView
- (void)didMoveToWindow {
    %orig;
    if (!gXRLClockHidden) return;
    Class element = objc_getClass("SAUIElementView");
    for (UIView *v = ((UIView *)self).superview; v; v = v.superview) {
        if ([v isKindOfClass:element]) { XRLGuardHide(v); break; }
    }
}
%end
%hook SAUIElementView
- (void)setHidden:(BOOL)hidden {
    %orig(hidden || (gXRLClockHidden && [gXRLHiddenLockElements containsObject:self]));
}
%end
%hook _SBAdaptiveKeyLineBackdropView
- (void)didMoveToWindow {
    %orig;
    if (!gXRLClockHidden) return;
    UIView *me = (UIView *)self;
    for (UIView *v in XRLKeylineGroup(me)) XRLGuardHide(v);
    if (CGRectIsEmpty(me.frame)) {   // 还没布局：下一轮再配一次那圈灰线
        dispatch_async(dispatch_get_main_queue(), ^{
            if (gXRLClockHidden && me.window) for (UIView *v in XRLKeylineGroup(me)) XRLGuardHide(v);
        });
    }
}
- (void)setHidden:(BOOL)hidden {
    %orig(hidden || (gXRLClockHidden && [gXRLHiddenLockElements containsObject:self]));
}
%end
%end

%group XRLAlwaysOnClock
%hook CSProminentDisplayViewController
- (void)viewDidLoad {
    %orig;
    [gXRLClockControllers addObject:self];
    if (gXRLClockHidden) ((UIViewController *)self).view.hidden = YES;
}
%end
%end

%ctor {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    BOOL defaults = XRLResponds("SBAlwaysOnDefaults", @[@"enableAlwaysOn", @"showWallpaperInAlwaysOn", @"showNotificationsInAlwaysOn"]);
    BOOL provider = XRLResponds("SBBacklightPlatformProvider", @[@"_updateAlwaysOnEnabled", @"isAlwaysOnEnabled"]);
    BOOL clock = XRLResponds("CSProminentDisplayViewController", @[@"viewDidLoad"]);
    // 三处都在才装：少一处就可能留下「开了全天候显示却关不掉」之类的半截状态
    if (!(defaults && provider)) {
        XRLDebugLog(@"AlwaysOn: skipped (defaults=%d provider=%d)", defaults, provider);
        return;
    }
    gXRLClockControllers = [NSHashTable weakObjectsHashTable];
    gXRLHomePills = [NSHashTable weakObjectsHashTable];
    gXRLHiddenLockElements = [NSHashTable weakObjectsHashTable];
    if (XRLResponds("CSAlwaysOnHomeAffordancePillView", @[@"didMoveToWindow", @"setHidden:"])) %init(XRLAlwaysOnPill);
    if (XRLResponds("SBUIProudLockIconView", @[@"didMoveToWindow"]) && XRLResponds("SAUIElementView", @[@"setHidden:"])
        && XRLResponds("_SBAdaptiveKeyLineBackdropView", @[@"didMoveToWindow", @"setHidden:"])) %init(XRLIslandLockGuard);
    if (XRLResponds("SBFAlwaysOnLiveRenderingAssertion", @[@"_startAutoInvalidationTimer", @"reason"])
        && XRLResponds("SBFAlwaysOnLiveRenderingBLSAssertionProvider", @[@"acquireWithExplanation:attributes:"])
        && XRLResponds("BLSHBacklightOSInterfaceProvider", @[@"startSuppressionServiceWithHandler:"])) %init(XRLLiveRendering);
#if XRL_DEBUG
    if (XRLResponds("SBFAlwaysOnLiveRenderingAssertionManager", @[@"_releaseLiveRenderingAssertionWithReason:", @"_acquireLiveRenderingAssertionProxy:", @"_releaseLiveRenderingAssertionProxy:", @"assertion:didCancelWithError:", @"assertion:didFailToAcquireWithError:"])
        && XRLResponds("SBFAlwaysOnLiveRenderingAssertion", @[@"initWithReason:timeout:invalidationHandler:"])) %init(XRLLiveRenderingDiag);
#endif
    %init(XRLAlwaysOnDefaults);
    %init(XRLAlwaysOnProvider);
    if (clock) %init(XRLAlwaysOnClock);
    if (XRLResponds("BLSHBacklightStateMachine", @[@"isAlwaysOnEnabled"])) %init(XRLAlwaysOnMachine);
    gXRLDisableReasons = [NSCountedSet new];
    if (XRLResponds("BLSHBacklightStateMachine", @[@"setAlwaysOnDisabledByAssertion:"])
        && XRLResponds("BLSHDisableAlwaysOnAttributeHandler", @[@"activateAttributes:fromAssertion:forService:", @"deactivateAttributes:fromAssertion:forService:"])) %init(XRLAlwaysOnLowPower);
#if XRL_DEBUG
    if (XRLResponds("BLSHBacklightStateMachine", @[@"platformProvider:didChangeAlwaysOnSetting:"])) %init(XRLAlwaysOnDiag);
#endif
    [NSNotificationCenter.defaultCenter addObserverForName:XRLDarkLampStateChanged object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *n) {
        static BOOL lastWanted, lastScreenOn;
        XRLLampController *c = [XRLLampController shared];
        BOOL wanted = c.darkLampWanted;
        BOOL screenOn = !c.inAlwaysOn && [XRLLampController shared].screenOnForAlwaysOn;
        // 屏幕已经断电（4）时才来未读：这时打开全天候显示，状态机会自己从 4 切到 3，但不发切换回调，
        // 时钟就藏不掉，熄屏会露出 AOD 时钟（例如 SpringBoard 重启后，屏幕已经黑了才补发通知）。
        // 所以先不开，保持全黑，等下次亮屏（下面的 wake）再准备
        gXRLWantedMirror = wanted;
        if (wanted != lastWanted && XRLLowPowerOnly()) XRLPushDisabledByAssertion();   // 低电量放行跟着变
        BOOL blackNow = !c.inAlwaysOn && !c.screenOnForAlwaysOn;
        BOOL deferOn = wanted && !lastWanted && blackNow;
        if (deferOn) XRLDebugLog(@"dark lamp: wanted while screen is off, wait for next wake");
        // 想要的值变了，或者刚亮屏（为下一次熄屏做准备）：重读一次
        else if (wanted != lastWanted || (wanted && screenOn && !lastScreenOn)) XRLRefreshAlwaysOn(wanted != lastWanted ? @"wanted changed" : @"wake");
        lastWanted = wanted;
        lastScreenOn = screenOn;
        XRLApplyClockHidden();
    }];
    // 进 AOD（3）之前先藏，免得变暗动画里时钟露出来；亮屏（1）之前先恢复，免得亮屏动画放完时钟才冒出来
    [NSNotificationCenter.defaultCenter addObserverForName:XRLBacklightWillChange object:nil queue:nil usingBlock:^(NSNotification *n) {
        long long state = [n.userInfo[@"state"] longLongValue];
        BOOL wanted = [XRLLampController shared].darkLampWanted;
#if XRL_DEBUG
        XRLLogStateMachine([NSString stringWithFormat:@"will %lld", state]);
#endif
        if (state == 3 && wanted) {
            XRLSetClockHidden(YES);
            XRLRefreshAlwaysOn(@"will sleep");   // 注销后第一次熄屏：afterInit 这时才是 1，当场让状态机重算
        }
        else if (state == 1) XRLSetClockHidden(NO);
    }];
    XRLDebugLog(@"AlwaysOn: installed (clock=%d)", clock);
}
