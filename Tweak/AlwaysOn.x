// 熄屏显示（测试版）：用户没开全天候显示时，有未读就在 SpringBoard 内部临时打开全天候显示（每秒约 1 次刷新的省电模式），
// 并把锁屏的时钟 / 日期藏起来，熄屏后屏幕上只剩灯。没有未读就恢复成普通熄屏（屏幕断电）。
// 不改用户的真实设置：只 hook SpringBoard 进程里读设置的地方（真机验证过）。
// - SBAlwaysOnDefaults -enableAlwaysOn / -showWallpaperInAlwaysOn / -showNotificationsInAlwaysOn：SpringBoard 读的设置
// - SBBacklightPlatformProvider -_updateAlwaysOnEnabled：重新读设置并通知背光状态机
// - CSProminentDisplayViewController：锁屏时钟 + 日期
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
static BOOL gXRLClockHidden;
static BOOL gXRLPassThrough;   // 重读时临时返回用户的真实设置，制造一次「关 → 开」变化



static BOOL XRLDarkLampForcing(void) {
    return !gXRLPassThrough && [XRLLampController shared].darkLampWanted;
}

static void XRLSetClockHidden(BOOL hide) {
    if (hide == gXRLClockHidden) return;
    gXRLClockHidden = hide;
    for (UIViewController *vc in gXRLClockControllers.allObjects) {
        if (vc.isViewLoaded) vc.view.hidden = hide;
    }
    XRLDebugLog(@"dark lamp: clock %@ (%lu views)", hide ? @"hidden" : @"shown", (unsigned long)gXRLClockControllers.count);
}

// 平时：只在强制的全天候显示里藏。切换时由 XRLBacklightWillChange 提前处理
static void XRLApplyClockHidden(void) {
    XRLLampController *c = [XRLLampController shared];
    // 熄屏时未读没了：背光不会自己从 AOD 切到断电，时钟先继续藏着（屏幕保持全黑），下次亮屏（will 1）再恢复
    if (!c.darkLampWanted) { if (!c.inAlwaysOn) XRLSetClockHidden(NO); }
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
    %init(XRLAlwaysOnDefaults);
    %init(XRLAlwaysOnProvider);
    if (clock) %init(XRLAlwaysOnClock);
    if (XRLResponds("BLSHBacklightStateMachine", @[@"isAlwaysOnEnabled"])) %init(XRLAlwaysOnMachine);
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
