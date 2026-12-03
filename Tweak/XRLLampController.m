#import "XRLLampController.h"
#import "XRLIslandHost.h"
#import "XRLArbiter.h"
#import "XRLColor.h"
#import "XRLUnreadModel.h"
#import "XRLCommon.h"

// AOD 下给灯所在的场景申请 SBFAlwaysOnLiveRenderingAssertion（实时渲染），让呼吸动画在 AOD 下继续跑；
// 拿不到断言就退回「常亮 + 最新颜色」。系统 10 秒后收回断言（实测），在那之前先切到常亮，让定格的那一帧是亮的。
// 每隔一段时间再呼吸一阵做不到：AOD 下处理器睡眠，dispatch 计时器不走（接力续期会被拖到十几秒后，真机日志）。
// 所以熄屏呼吸不是「8 秒」时不接力，而是让这张断言一直有效（AlwaysOn.x 去掉两道 10 秒限制 + 拦下智能小憩），到时间再放掉
// （处理器一直醒着，费电：实测「一直」约为 8 秒档的 1.5 倍），见 -xrl_aodTick:
#define XRL_AOD_BREATHE  8.0

// 「打开 App 视为已读」的记录，跨注销保留（注销后系统会把现存通知重新 post）
#define XRL_READ_FILE @"/var/mobile/Library/Caches/com.xyrith.xrlens.read.plist"

// 灯放在灵动岛里系统隐私点的位置（Face ID 和前置镜头之间），通过投影显示（XRLIslandHost）
// 系统点中心相对灵动岛默认 frame 中心的偏移（pt）：实测点中心 (236.5, 29.8)，岛中心 (215.0, 29.65)。iPhone16,2
static const CGPoint kXRLDotOffset = {21.5, 0.15};
// 拿不到灵动岛控制器时的退路：iPhone 15 Pro Max 实测的默认 frame。其他机型未验证
static const CGRect kXRLFallbackIsland = {{152.3, 11.3}, {125.3, 36.7}};

// 灵动岛空闲时走省电路径直接画黑色胶囊，灵动岛场景不参与合成，投影也就看不到（真机：只有点按 / Face ID / 系统点亮着时可见）。
// 灯亮期间持有 SBSystemApertureController -overrideContainerRenderingStyleAssertion:0，让灵动岛保持合成；灯灭立即释放。
// 样式值 0 是真机上逐个试 0–3 定下来的。返回 SAAssertion，用 -invalidateWithReason: 释放
static const long long kXRLRenderingStyle = 0;

NSString *const XRLDarkLampStateChanged = @"XRLDarkLampStateChanged";
NSString *const XRLBacklightWillChange = @"XRLBacklightWillChange";

@implementation XRLLampController {
    XRLIslandHost *_host;
    id _renderAssertion;
    __weak id _apertureController;
    BOOL _screenOn;
    BOOL _alwaysOn;
    BOOL _apertureEmpty;
    BOOL _privacyVisible;
    BOOL _lastVisible;
    XRLLampSource _lastSource;

    XRLUnreadModel *_model;
    NSString *_frontApp;
    NSMutableOrderedSet<NSString *> *_seenApps;
    dispatch_queue_t _ioQueue;
    BOOL _readSavePending;
    NSMutableArray *_liveAssertions;   // AOD 实时渲染断言
    BOOL _aodResting;
    BOOL _aodRestOff;   // 呼吸到时间、用户选了不常亮：这次熄屏改成真正断电，亮屏时清掉
    BOOL _darkLampWanted;
    BOOL _plugged, _batteryFull, _focusActive;
    BOOL _quietActive;
    dispatch_source_t _quietTimer;       // 定时关闭的下一个边界（只留一个，重排时改时间）
    NSDate *_statusWatchUntil;
    NSDictionary *_lastStatus;
    BOOL _statusWritePending;
    float _batteryLevel;
    BOOL _userAlwaysOn;                  // AOD 里这一阵呼吸结束，定格在常亮
    NSUInteger _aodGeneration;
    BOOL _dimmed;            // 防烧屏：未读放久了降亮度
    NSUInteger _dimGeneration;
}

+ (instancetype)shared {
    static XRLLampController *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [XRLLampController new]; });
    return instance;
}

- (instancetype)init {
    if ((self = [super init])) {
        _screenOn = YES;        // 注销后屏幕一定是亮的；Display.x 启动时会用 Darwin 状态校正
        _apertureEmpty = YES;   // 第一次回调在加载后约 2 秒内到达
        _batteryLevel = -1;
        _model = [XRLUnreadModel new];
        [_model restoreRead:[NSDictionary dictionaryWithContentsOfFile:XRL_READ_FILE]];
        _ioQueue = dispatch_queue_create("com.xyrith.xrlens.io", DISPATCH_QUEUE_SERIAL);
        // 低电量模式下系统会禁用全天候显示，熄屏显示跟随系统不亮；切换时重新判断
        [NSNotificationCenter.defaultCenter addObserverForName:NSProcessInfoPowerStateDidChangeNotification object:nil
                                                         queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            XRLDebugLog(@"signal lowPowerMode=%d", NSProcessInfo.processInfo.lowPowerModeEnabled);
            [[XRLLampController shared] update];
        }];
    }
    return self;
}

#pragma mark - 信号

- (void)setScreenOn:(BOOL)on {
    if (on == _screenOn) return;
    _screenOn = on;
    XRLDebugLog(@"signal screenOn=%d", on);
    XRLBatteryLog(on ? @"screen-on" : @"screen-off");
    [self update];
}

- (void)setScreenOn:(BOOL)on alwaysOn:(BOOL)aod {
    if (on == _screenOn && aod == _alwaysOn) return;
    BOOL enteringAOD = aod && !_alwaysOn;
    _screenOn = on;
    _alwaysOn = aod;
    if (on) _aodRestOff = NO;
    XRLDebugLog(@"signal screenOn=%d alwaysOn=%d", on, aod);
    XRLBatteryLog(on ? @"screen-on" : (aod ? @"screen-off-aod" : @"screen-off"));
    [NSNotificationCenter.defaultCenter postNotificationName:XRLDarkLampStateChanged object:self];
    _aodGeneration++;
    if (enteringAOD) [self xrl_aodBreatheNow];
    [self update];
}

- (void)setApertureEmpty:(BOOL)empty {
    if (empty == _apertureEmpty) return;
    _apertureEmpty = empty;
    XRLDebugLog(@"signal apertureEmpty=%d", empty);
    [self update];
}

- (void)setApertureController:(id)controller {
    if (controller != _apertureController) [self xrl_holdRendering:NO];
    _apertureController = controller;
    XRLDebugLog(@"signal apertureController=%p", controller);
    [self update];
}

- (void)setPrivacyIndicatorVisible:(BOOL)visible {
    if (visible == _privacyVisible) return;
    _privacyVisible = visible;
    XRLDebugLog(@"signal privacyVisible=%d", visible);

    [self update];
}

- (void)setBatteryPlugged:(BOOL)plugged full:(BOOL)full level:(float)level {
    BOOL lowBefore = [self xrl_lowBattery];
    BOOL same = plugged == _plugged && full == _batteryFull;
    _batteryLevel = level;
    BOOL lowNow = [self xrl_lowBattery];
    static BOOL first = YES;
    if (same && lowBefore == lowNow && !first) return;   // 电量变化但没跨过阈值：不用重算
    first = NO;
    _plugged = plugged;
    _batteryFull = full;
    XRLDebugLog(@"signal battery plugged=%d full=%d level=%.2f low=%d", plugged, full, level, [self xrl_lowBattery]);
    [self update];
}

- (BOOL)xrl_lowBattery {
    if (_batteryLevel < 0) return NO;
    return _batteryLevel < [[XRLPrefs shared] doubleForKey:kXRLLowBatteryLevel fallback:XRL_LOWBAT_DEFAULT min:XRL_LOWBAT_MIN max:XRL_LOWBAT_MAX];
}

- (void)setFocusActive:(BOOL)active reason:(NSString *)reason {
    if (active == _focusActive) return;
    _focusActive = active;
    XRLDebugLog(@"signal focus=%d (%@)", active, reason);
    [self update];
}

#pragma mark - 设置页：状态卡 / 全部熄灯 / 测试

- (void)statusRequested {
    _statusWatchUntil = [NSDate dateWithTimeIntervalSinceNow:120];
    _lastStatus = nil;   // 强制写一次
    [self update];
}

- (void)clearAllUnread {
    BOOL changed = NO;
    for (NSString *b in _model.activeBundles) changed = [_model markBundleRead:b] || changed;
    XRLDebugLog(@"clear all unread (changed=%d)", changed);
    if (changed) {
        [self xrl_saveReadSoon];
        [self update];
    }
}

- (void)postTestNotification {
    NSString *nid = [NSString stringWithFormat:@"test-%.0f", NSDate.date.timeIntervalSince1970 * 1000];
    [self notificationPosted:nid bundle:XRL_TEST_BUNDLE];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(10 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self notificationWithdrawn:nid bundle:XRL_TEST_BUNDLE];
    });
}

// 设置页开着（请求后 2 分钟内）才算状态卡、写文件；平时什么都不做
- (BOOL)xrl_statusWatched {
    return _statusWatchUntil && _statusWatchUntil.timeIntervalSinceNow > 0;
}

// 状态没变不写
- (void)xrl_reportStatus:(NSDictionary *)status {
    if ([status isEqualToDictionary:_lastStatus]) return;
    _lastStatus = status;
    if (_statusWritePending) return;
    _statusWritePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_statusWritePending = NO;
        NSDictionary *snapshot = self->_lastStatus;
        dispatch_async(self->_ioQueue, ^{
            [snapshot writeToFile:XRL_STATUS_FILE atomically:YES];
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(XRL_STATUS_UPDATED), NULL, NULL, YES);
        });
    });
}

#pragma mark - 定时不亮

// 现在在不在时段内；顺便把唯一的计时器拨到下一个边界（熄屏时处理器睡着，亮屏会重新 update）
- (BOOL)xrl_quietNow {
    XRLPrefs *prefs = [XRLPrefs shared];
    if (![prefs boolForKey:kXRLQuietEnabled fallback:NO]) {
        if (_quietTimer) dispatch_source_set_timer(_quietTimer, DISPATCH_TIME_FOREVER, DISPATCH_TIME_FOREVER, 0);
        return NO;
    }
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond fromDate:NSDate.date];
    NSInteger now = c.hour * 60 + c.minute, next = 0;
    BOOL inside = XRLQuietWindowContains([prefs integerForKey:kXRLQuietStart fallback:XRL_QUIET_START_DEFAULT],
                                         [prefs integerForKey:kXRLQuietEnd fallback:XRL_QUIET_END_DEFAULT], now, &next);
    if (!_quietTimer) {
        _quietTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
        __weak typeof(self) weakSelf = self;
        dispatch_source_set_event_handler(_quietTimer, ^{ [weakSelf update]; });
        dispatch_resume(_quietTimer);
    }
    double secs = next * 60.0 - c.second + 1;
    dispatch_source_set_timer(_quietTimer, dispatch_walltime(NULL, (int64_t)(secs * NSEC_PER_SEC)), DISPATCH_TIME_FOREVER, NSEC_PER_SEC);
    return inside;
}

- (void)prefsChanged {
    [_host.lampView stop];   // 样式变了：从头重建动画
    [self update];
}

#pragma mark - 通知

- (BOOL)xrl_isLocked {
    id manager = XRLSafeCall(XRLClass("SBLockScreenManager"), @"sharedInstance");
    return XRLSafeBool(manager, @"isUILocked", !_screenOn);
}

// 前台 App 就是它、而且没锁屏：用户正看着，算已读
- (BOOL)xrl_isViewing:(NSString *)bundleID {
    if (!bundleID || ![bundleID isEqualToString:_frontApp]) return NO;
    if (![[XRLPrefs shared] boolForKey:kXRLClearOnOpen fallback:YES]) return NO;
    return _screenOn && ![self xrl_isLocked];
}

- (void)notificationPosted:(NSString *)notificationID bundle:(NSString *)bundleID {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self notificationPosted:notificationID bundle:bundleID]; });
        return;
    }
    if (!notificationID.length || !bundleID.length) return;
    [self xrl_noteSeenApp:bundleID];
    NSUInteger before = [_model countForBundle:bundleID];
    BOOL changed = [_model addNotification:notificationID bundle:bundleID];
    BOOL isNew = [_model countForBundle:bundleID] > before;   // 同一条重复 post（App 更新内容、注销后重建）不算新
    if ([self xrl_isViewing:bundleID]) {
        changed = [_model markBundleRead:bundleID] || changed;
        [self xrl_saveReadSoon];
    }
    if (isNew) [self xrl_restartDimTimer];
    XRLDebugLog(@"post %@ %@ → unread=%@", bundleID, notificationID, [_model.activeBundles componentsJoinedByString:@","]);
    if (changed) [self update];
}

- (void)notificationWithdrawn:(NSString *)notificationID bundle:(NSString *)bundleID {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self notificationWithdrawn:notificationID bundle:bundleID]; });
        return;
    }
    if (!notificationID.length || !bundleID.length) return;
    BOOL hadRead = _model.readSnapshot[bundleID] != nil;
    BOOL changed = [_model removeNotification:notificationID bundle:bundleID];
    if (hadRead) [self xrl_saveReadSoon];
    XRLDebugLog(@"withdraw %@ %@ → unread=%@", bundleID, notificationID, [_model.activeBundles componentsJoinedByString:@","]);
    if (changed) [self update];
}

- (void)setFrontApp:(NSString *)bundleID {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self setFrontApp:bundleID]; });
        return;
    }
    // 同一次切换会调 1–3 次：值没变就跳过
    if (bundleID == _frontApp || [bundleID isEqualToString:_frontApp]) return;
    _frontApp = [bundleID copy];
    XRLDebugLog(@"front app %@", bundleID ?: @"(none)");
    [self xrl_markFrontAppRead];
}

- (void)lockStateChanged {
    XRLDebugLog(@"lock state: locked=%d", [self xrl_isLocked]);
    [self xrl_markFrontAppRead];
    [self update];
}

- (void)xrl_markFrontAppRead {
    if (![self xrl_isViewing:_frontApp]) return;
    if ([_model markBundleRead:_frontApp]) {
        XRLDebugLog(@"opened %@ → read, unread=%@", _frontApp, [_model.activeBundles componentsJoinedByString:@","]);
        [self xrl_saveReadSoon];
        [self update];
    }
}

// 合并 1 秒内的多次变化（清除全部会连着 withdraw 十几条）再写一次文件
- (void)xrl_saveReadSoon {
    if (_readSavePending) return;
    _readSavePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_readSavePending = NO;
        NSDictionary *snapshot = self->_model.readSnapshot;
        dispatch_async(self->_ioQueue, ^{ [snapshot writeToFile:XRL_READ_FILE atomically:YES]; });
    });
}

// 收到过通知的 App 记进 seenApps，设置页的 App 列表从这里取
- (void)xrl_noteSeenApp:(NSString *)bundleID {
    if (!_seenApps) {
        _seenApps = [NSMutableOrderedSet orderedSet];
        for (id b in [[XRLPrefs shared] arrayForKey:kXRLSeenApps]) if ([b isKindOfClass:[NSString class]]) [_seenApps addObject:b];
        [_seenApps removeObject:@"com.xyrith.xrlens.fake"];
    }
    if ([bundleID hasPrefix:@"com.xyrith.xrlens"]) return;   // 调试用的假未读不进 App 列表
    if ([_seenApps containsObject:bundleID]) return;
    [_seenApps addObject:bundleID];
    NSArray *all = _seenApps.array;
    dispatch_async(_ioQueue, ^{ XRLWritePref(kXRLSeenApps, all, NO); });
}

#pragma mark - 熄屏显示（测试版）

- (BOOL)darkLampWanted { return _darkLampWanted; }
- (BOOL)liveRenderingUnlimited { return [[XRLPrefs shared] integerForKey:kXRLAODBreathe fallback:0] != 0; }

#if XRL_DEBUG
- (NSString *)batteryLogState {
    XRLPrefs *p = [XRLPrefs shared];
    return [NSString stringWithFormat:@"screen=%d aod=%d userAOD=%d unread=%lu darkLamp=%d breathe=%ld",
            _screenOn, _alwaysOn, _userAlwaysOn, (unsigned long)_model.activeBundles.count,
            [p boolForKey:kXRLDarkLamp fallback:NO], (long)[p integerForKey:kXRLAODBreathe fallback:0]];
}
#endif
- (BOOL)inAlwaysOn { return _alwaysOn; }
- (BOOL)screenOnForAlwaysOn { return _screenOn; }

- (void)setUserAlwaysOnEnabled:(BOOL)enabled {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self setUserAlwaysOnEnabled:enabled]; });
        return;
    }
    if (enabled == _userAlwaysOn) return;
    _userAlwaysOn = enabled;
    XRLDebugLog(@"user always-on setting=%d", enabled);
    [self update];
}

- (void)xrl_updateDarkLamp:(BOOL)hasUnread {
    XRLPrefs *prefs = [XRLPrefs shared];
    BOOL want = prefs.enabled && [prefs boolForKey:kXRLDarkLamp fallback:NO] && hasUnread && !_userAlwaysOn
             && (!NSProcessInfo.processInfo.lowPowerModeEnabled || [prefs boolForKey:kXRLAODLowPower fallback:NO]) && !_aodRestOff;
    if (want == _darkLampWanted) return;
    _darkLampWanted = want;
    XRLDebugLog(@"dark lamp %@", want ? @"on" : @"off");
    [NSNotificationCenter.defaultCenter postNotificationName:XRLDarkLampStateChanged object:self];
    // 熄屏显示中撤掉强制（呼吸结束 / 未读清空 / 开了低电量）：真机上系统当场自己断电（3→4），
    // 但不走 _notifyObserversDidTransition…，我们的状态会停在 AOD。等系统处理完读一次背光，是 4 就自己同步
    if (!want && _alwaysOn && !_screenOn) {
        BOOL forceOff = _aodRestOff;
        for (NSNumber *d in @[@0, @0.5]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self xrl_syncBacklightOff:forceOff && d.doubleValue == 0];
            });
        }
    }
}

- (void)xrl_syncBacklightOff:(BOOL)forceOff {
    if (!_alwaysOn || _screenOn || _darkLampWanted) return;   // 已同步 / 已亮屏 / 又要强制了
    id bl = XRLSafeCall(XRLClass("SBBacklightController"), @"sharedInstance");
    SEL sel = NSSelectorFromString(@"setBacklightState:source:animated:completion:");
    // 呼吸结束不常亮：补一次断电（系统已自己断了就什么也不做），不留灵动岛描边和锁
    if (forceOff && [bl respondsToSelector:sel]) ((void (*)(id, SEL, long long, long long, BOOL, id))objc_msgSend)(bl, sel, 4, 8, YES, nil);
    if (![bl respondsToSelector:@selector(backlightState)]) return;
    long long state = [[(NSObject *)bl valueForKey:@"backlightState"] longLongValue];
    XRLDebugLog(@"dark lamp off while AOD: backlightState=%lld%@", state, forceOff ? @" (forced off)" : @"");
    if (state == 4) [self setScreenOn:NO alwaysOn:NO];
}

#pragma mark - 防烧屏

// 每来一条新通知就恢复原亮度、重新计时；XRL_DIM_AFTER 秒内没有新通知就降亮度。一次性 dispatch_after，不轮询
- (void)xrl_restartDimTimer {
    NSUInteger gen = ++_dimGeneration;
    if (_dimmed) {
        _dimmed = NO;
        XRLDebugLog(@"dim off (new notification)");
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(XRL_DIM_AFTER * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != self->_dimGeneration || !self->_model.hasUnread) return;
        self->_dimmed = YES;
        XRLDebugLog(@"dim on (no new notification for %d s)", XRL_DIM_AFTER);
        [self update];
    });
}

#pragma mark - 几何

- (CGRect)xrl_islandFrame {
    id controller = _apertureController;
    SEL sel = NSSelectorFromString(@"defaultIslandFrameInCoordinateSpace:");
    if ([controller respondsToSelector:sel]) {
        CGRect r = ((CGRect (*)(id, SEL, id))objc_msgSend)(controller, sel, UIScreen.mainScreen.coordinateSpace);
        if (!CGRectIsEmpty(r) && !CGRectIsNull(r)) return r;
    }
    CGFloat midX = CGRectGetMidX(UIScreen.mainScreen.bounds);
    return CGRectMake(midX - kXRLFallbackIsland.size.width / 2, kXRLFallbackIsland.origin.y,
                      kXRLFallbackIsland.size.width, kXRLFallbackIsland.size.height);
}

- (CGFloat)xrl_diameter {
    double size = [[XRLPrefs shared] doubleForKey:kXRLSize fallback:XRL_SIZE_DEFAULT min:XRL_SIZE_MIN max:XRL_SIZE_MAX];
    return XRL_PRIVACY_DOT_DIAMETER * size;
}

- (CGPoint)xrl_dotCenterForIsland:(CGRect)island {
    return CGPointMake(CGRectGetMidX(island) + kXRLDotOffset.x, CGRectGetMidY(island) + kXRLDotOffset.y);
}

#if XRL_DEBUG || XRL_PROBE
- (void)logChain:(NSString *)reason {
    [_host logChain:reason];
}
#endif

#pragma mark - 显示

- (void)xrl_holdRendering:(BOOL)hold {
    if (hold == (_renderAssertion != nil)) return;
    if (hold) {
        id controller = _apertureController;
        SEL sel = NSSelectorFromString(@"overrideContainerRenderingStyleAssertion:");
        if (![controller respondsToSelector:sel]) return;
        _renderAssertion = ((id (*)(id, SEL, long long))objc_msgSend)(controller, sel, kXRLRenderingStyle);
        XRLDebugLog(@"rendering assertion acquired: %@", _renderAssertion);
    } else {
        id a = _renderAssertion;
        _renderAssertion = nil;
        SEL inv = NSSelectorFromString(@"invalidateWithReason:");
        if ([a respondsToSelector:inv]) ((void (*)(id, SEL, id))objc_msgSend)(a, inv, @"xrlens lamp off");
        XRLDebugLog(@"rendering assertion released");
    }
}

- (BOOL)xrl_holdLiveRendering:(BOOL)hold {
    if (!hold) {
        if (!_liveAssertions.count) return NO;
        for (id a in _liveAssertions) if ([a respondsToSelector:@selector(invalidate)]) [a invalidate];
        _liveAssertions = nil;
        XRLDebugLog(@"AOD live rendering released");
        return NO;
    }
    if (_liveAssertions.count) return YES;
    id provider = XRLSafeCall(XRLClass("SBFAlwaysOnLiveRenderingAssertionProvider"), @"sharedInstance");
    SEL sel = NSSelectorFromString(@"acquireLiveRenderingAssertionForUIScene:reason:");
    if (![provider respondsToSelector:sel]) return NO;
    _liveAssertions = [NSMutableArray array];
    for (UIWindowScene *scene in [_host scenes]) {
        id a = ((id (*)(id, SEL, id, id))objc_msgSend)(provider, sel, scene, @"xrlens lamp");
        if (a) [_liveAssertions addObject:a];
    }
    XRLDebugLog(@"AOD live rendering acquired: %lu", (unsigned long)_liveAssertions.count);
#if XRL_DEBUG
    // 调研：量系统多久收回断言（每 2 秒看一次 isValid，最多 3 分钟，只记变化）
    NSArray *watched = [_liveAssertions copy];
    NSDate *start = [NSDate date];
    __block BOOL wasValid = YES;
    for (int t = 2; t <= 180; t += 2) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!wasValid) return;
            BOOL valid = NO;
            for (id x in watched) valid = valid || XRLSafeBool(x, @"isValid", NO);
            if (!valid) {
                wasValid = NO;
                XRLDebugLog(@"AOD live rendering became invalid after %.0f s", -start.timeIntervalSinceNow);
            }
        });
    }
#endif
    return _liveAssertions.count > 0;
}

// 熄屏呼吸的节奏见下面 -xrl_aodBreatheNow / -xrl_aodTick:start:limit:
// 接力：先拿新的再放旧的，中间不留空档
- (void)xrl_renewLiveRendering {
    NSArray *old = _liveAssertions;
    _liveAssertions = nil;
    BOOL ok = [self xrl_holdLiveRendering:YES];
    for (id a in old) if ([a respondsToSelector:@selector(invalidate)]) [a invalidate];
#if XRL_DEBUG
    static NSUInteger renewals;
    XRLDebugLog(@"AOD live rendering renewed (#%lu, ok=%d)", (unsigned long)++renewals, ok);
#else
    (void)ok;
#endif
}

// 熄屏后呼吸多久（Beta 偏好 kXRLAODBreathe）：0 = 一阵（XRL_AOD_BREATHE 秒）后定格，>0 = 秒数，<0 = 一直。
// 断言 10 秒失效，所以每 XRL_AOD_BREATHE 秒接力一次；到时间了切常亮单色（定格亮的一帧）再放断言
- (void)xrl_aodBreatheNow {
    NSUInteger gen = _aodGeneration;
    _aodResting = NO;
    [self update];
    NSInteger limit = [[XRLPrefs shared] integerForKey:kXRLAODBreathe fallback:0];
    [self xrl_aodTick:gen start:[NSDate date] limit:limit];
}

- (void)xrl_aodTick:(NSUInteger)gen start:(NSDate *)start limit:(NSInteger)limit {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(XRL_AOD_BREATHE * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (gen != self->_aodGeneration) return;
        double elapsed = -start.timeIntervalSinceNow;
        BOOL more = limit < 0 || (limit > 0 && elapsed + XRL_AOD_BREATHE <= limit);
        if (more && self->_alwaysOn && self->_liveAssertions.count) {
            BOOL valid = NO;
            for (id a in self->_liveAssertions) valid = valid || XRLSafeBool(a, @"isValid", NO);
            if (!valid) [self xrl_renewLiveRendering];   // 断言不自动失效时一张用到底；被系统收回了才重新申请
            [self xrl_aodTick:gen start:start limit:limit];
            return;
        }
        XRLDebugLog(@"AOD breathing done after %.0f s, freezing", elapsed);
        self->_aodResting = YES;
        [self update];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (gen == self->_aodGeneration) [self xrl_holdLiveRendering:NO];
        });
    });
}

- (void)xrl_hide:(BOOL)teardown {
    [self xrl_holdLiveRendering:NO];
    [self xrl_holdRendering:NO];
    if (!_host) return;
    if (teardown) {
        [_host teardown];   // 关闭插件：拆掉全部视图，不留残留
        _host = nil;
    } else {
        [_host setVisible:NO];
    }
}

#pragma mark - 裁决

- (NSDictionary *)xrl_statusWithInput:(XRLArbiterInput)in output:(XRLArbiterOutput)out {
    NSString *state = @"off", *reason = @"none";
    BOOL hasSomething = in.hasUnread || (in.chargeLampOn && in.charging) || (in.lowBatteryLampOn && in.lowBattery && !in.charging);
    if (out.visible) state = @"lit", reason = @"";
    else if (!in.enabled) reason = @"disabled";
    else if (!hasSomething) reason = @"none";
    else {
        state = @"aside";
        if (in.quietActive) reason = @"quiet";
        else if (in.focusActive && in.focusRule == XRLFocusRuleSuppress && !in.charging && !(in.lowBatteryLampOn && in.lowBattery)) reason = @"focus";
        else if (in.privacy != XRLPrivacyNone) reason = @"privacy";
        else if (!in.apertureIdle) reason = @"aperture";
        else if (in.display == XRLDisplayOff) reason = @"screen";
        else reason = @"other";
    }
    NSMutableArray *apps = [NSMutableArray array];
    XRLPrefs *prefs = [XRLPrefs shared];
    for (NSString *b in _model.activeBundles.reverseObjectEnumerator) {   // 最新的在前
        if (![prefs lampAllowedForBundle:b]) continue;
        [apps addObject:@{@"b": b, @"c": [prefs hexForBundle:b], @"n": @([_model countForBundle:b])}];
    }
    NSMutableDictionary *d = [@{@"state": state, @"reason": reason, @"source": @(out.source), @"apps": apps,
                                @"mode": @([prefs integerForKey:kXRLMode fallback:XRLLampModeBreathe]),
                                @"period": @([prefs doubleForKey:kXRLPeriod fallback:XRL_PERIOD_DEFAULT min:XRL_PERIOD_MIN max:XRL_PERIOD_MAX])} mutableCopy];
    if (in.quietActive) d[@"quietEnd"] = @([prefs integerForKey:kXRLQuietEnd fallback:XRL_QUIET_END_DEFAULT]);
    return d;
}

- (void)update {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self update]; });
        return;
    }
    XRLPrefs *prefs = [XRLPrefs shared];
    XRLArbiterInput in = {0};
    in.enabled = prefs.enabled;
    in.display = _screenOn ? XRLDisplayOn : (_alwaysOn ? XRLDisplayAOD : XRLDisplayOff);
    // 灯和系统隐私点在同一个位置：系统点在显示就隐藏
    in.privacy = _privacyVisible ? XRLPrivacyUnknown : XRLPrivacyNone;
    in.apertureIdle = _apertureEmpty;
    // 锁屏时灵动岛里一直有锁图标（apertureEmpty=0），按原规则灯会一直让开：锁屏时不管灵动岛有没有内容都亮
    if (!_apertureEmpty && in.display != XRLDisplayOff && [self xrl_isLocked]) in.apertureIdle = YES;

    NSArray<NSString *> *colors = [prefs lampColorsForBundles:_model.activeBundles];
    in.hasUnread = colors.count > 0;
    [self xrl_updateDarkLamp:in.hasUnread];
    if (!_model.hasUnread && _dimmed) {
        _dimmed = NO;   // 全部看完：下一批从原亮度开始
        _dimGeneration++;
    }
    BOOL quiet = [self xrl_quietNow];
    if (quiet != _quietActive) XRLDebugLog(@"quiet hours %@", quiet ? @"on" : @"off");
    _quietActive = quiet;
    in.quietActive = quiet;
    in.focusActive = _focusActive;
    in.focusRule = (XRLFocusRule)[prefs integerForKey:kXRLFocusRule fallback:XRLFocusRuleKeepLit];
    in.chargeLampOn = [prefs boolForKey:kXRLChargeLamp fallback:NO];
    in.charging = _plugged;
    in.batteryFull = _batteryFull;
    in.lowBatteryLampOn = [prefs boolForKey:kXRLLowBatteryLamp fallback:NO];
    in.lowBattery = [self xrl_lowBattery];
    in.preferredSide = XRLLampSideRight;   // 0.1.0 灯在岛内，没有左右之分
    XRLArbiterOutput out = XRLArbitrate(in);

    if (out.visible != _lastVisible) {
        XRLDebugLog(@"lamp %@ (enabled=%d display=%ld locked=%d apertureEmpty=%d privacy=%d colors=%lu source=%ld)", out.visible ? @"show" : @"hide",
                    in.enabled, (long)in.display, [self xrl_isLocked], _apertureEmpty, _privacyVisible, (unsigned long)colors.count, (long)out.source);
        _lastVisible = out.visible;
    }
    if (out.visible && out.source != _lastSource) XRLDebugLog(@"lamp source %ld", (long)out.source);
    _lastSource = out.source;
    if ([self xrl_statusWatched]) [self xrl_reportStatus:[self xrl_statusWithInput:in output:out]];
    if (!out.visible) {
        [self xrl_hide:!in.enabled];
        return;
    }
    // 熄屏呼吸到时间了，用户选了不常亮：直接熄灯（屏幕保持全黑）
    if (in.display == XRLDisplayAOD && _aodResting && ![prefs boolForKey:kXRLAODRestLamp fallback:NO]) {
        [self xrl_hide:NO];
        // 是我们强制打开的全天候显示：直接让屏幕断电（不留灵动岛描边和锁图标）。用户自己开的全天候显示不动
        if (_darkLampWanted && !_aodRestOff) {
            _aodRestOff = YES;
            [self xrl_updateDarkLamp:in.hasUnread];   // 撤掉强制：断电和状态同步在里面做
        }
        return;
    }

    if (!_host) _host = [XRLIslandHost new];
    if (![_host attach]) {
        // 灵动岛视图还没准备好（刚注销）：稍后再试一次
        _lastVisible = NO;
        static BOOL retryPending;
        if (!retryPending) {
            retryPending = YES;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                retryPending = NO;
                [self update];
            });
        }
        return;
    }
    CGFloat d = [self xrl_diameter];
    _host.lampView.diameter = d;
    CGRect island = [self xrl_islandFrame];
    [_host layoutWithIsland:island dotCenter:[self xrl_dotCenterForIsland:island]];
    // AOD 下系统冻结动画，只显示进入 AOD 那一刻的画面（真机验证）。能拿到实时渲染断言就照常动，
    // 拿不到就固定显示最新那个 App 的颜色
    // 显示什么：全部跟「样式」的模式走（所有状态都有呼吸感，灵感来自 Xperia 的通知灯）。
    // 通知 = 各 App 颜色；充电 / 充满 = 各自颜色；低电量 = 低电量色，周期 × 2（更慢，和别的区分开）
    XRLLampMode mode = (XRLLampMode)[prefs integerForKey:kXRLMode fallback:XRLLampModeBreathe];
    double period = [prefs doubleForKey:kXRLPeriod fallback:XRL_PERIOD_DEFAULT min:XRL_PERIOD_MIN max:XRL_PERIOD_MAX];
    double dim = 1.0;
    switch (out.source) {
        case XRLLampSourceCharging:
            colors = @[XRLSanitizedHex([prefs stringForKey:kXRLChargeColor], XRL_COLOR_CHARGING)];
            break;
        case XRLLampSourceFull:
            colors = @[XRLSanitizedHex([prefs stringForKey:kXRLFullColor], XRL_COLOR_FULL)];
            break;
        case XRLLampSourceLowBattery:
            colors = @[XRLSanitizedHex([prefs stringForKey:kXRLLowBatteryColor], XRL_COLOR_LOWBAT)];
            period *= 2;
            break;
        default:
            dim = _dimmed ? XRL_DIM_FACTOR : 1.0;   // 防烧屏只管通知
            break;
    }
    BOOL frozen = NO;
    if (in.display == XRLDisplayAOD) frozen = _aodResting || ![self xrl_holdLiveRendering:YES];
    else [self xrl_holdLiveRendering:NO];
    if (frozen && colors.count > 1) colors = @[colors.lastObject];
    XRLCyclePlan *plan = [XRLCyclePlan planWithColors:colors
                                                 mode:frozen ? XRLLampModeSteady : mode   // AOD 下动画被冻住，呼吸 / 闪烁会停在随机的一帧
                                               period:period
                                           brightness:[prefs doubleForKey:kXRLBrightness fallback:XRL_BRIGHTNESS_DEFAULT min:XRL_BRIGHTNESS_MIN max:XRL_BRIGHTNESS_MAX] * dim];
    [_host setVisible:YES];
    [_host.lampView applyPlan:plan];
    [self xrl_holdRendering:YES];
#if XRL_DEBUG
    static BOOL logged;
    if (!logged) {
        logged = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self logChain:@"idle +2s"]; });
    }
#endif
}

@end
