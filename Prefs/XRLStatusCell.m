#import "XRLStatusCell.h"
#import "XRLAppInfo.h"
#import "XRLLocalize.h"
#import "XRLColor.h"
#import "XRLPrefs.h"
#import "XRLLampView.h"
#import "XRLArbiter.h"
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSListController.h>

static const CGFloat kPill = 24;
// 顶部两张一样大的卡片：左边灵动岛示意（灯在里面呼吸）+ 状态；右边总开关 + 两个按钮。有未读时 App 标签排在下面
static const CGFloat kScale = 1.0, kTile = 150, kTileGap = 12;
static const CGFloat kIslandWidth = 125.3 * kScale, kIslandHeight = 36.7 * kScale;
static const CGFloat kDotOffset = 21.5 * kScale;   // 灯在胶囊中心偏右（实测值 × 放大）
// 灭着时改了样式，示意灯演示几秒再灭
static const NSTimeInterval kStyleDemo = 4;

@interface XRLStatusCell ()
- (void)xrl_reload;
- (void)xrl_styleChanged;
@end

static void XRLStatusUpdated(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    __weak XRLStatusCell *weakCell = (__bridge XRLStatusCell *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakCell xrl_reload]; });
}

static void XRLStatusPrefsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    __weak XRLStatusCell *weakCell = (__bridge XRLStatusCell *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakCell xrl_styleChanged]; });
}

static void XRLPost(const char *name) {
    CFStringRef n = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), n, NULL, NULL, YES);
    CFRelease(n);
}

@implementation XRLStatusCell {
    UIView *_left, *_right, *_island;
    UILabel *_enableLabel;
    XRLLampView *_lamp;
    UISwitch *_enable;
    UILabel *_title, *_reason;
    NSMutableArray<UIView *> *_pills;
    UIButton *_clearButton, *_testButton;
    NSDictionary *_status;
    NSTimer *_keepAlive;
    NSDate *_demoUntil;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier specifier:specifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    self.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    self.backgroundColor = UIColor.clearColor;
    _island = [UIView new];
    _island.backgroundColor = UIColor.blackColor;
    _island.layer.cornerRadius = kIslandHeight / 2;
    _island.layer.cornerCurve = kCACornerCurveContinuous;
    _island.layer.borderWidth = 1;
    _island.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    _lamp = [[XRLLampView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
    _lamp.layer.shadowOffset = CGSizeZero;
    _lamp.layer.shadowRadius = 5;
    _lamp.layer.shadowOpacity = 0.9;   // 柔光：阴影跟着灯的透明度一起呼吸
    [_island addSubview:_lamp];

    _left = [UIView new];
    _right = [UIView new];
    for (UIView *t in @[_left, _right]) {
        t.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        t.layer.cornerRadius = 16;
        t.layer.cornerCurve = kCACornerCurveContinuous;
    }
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _title.textAlignment = NSTextAlignmentCenter;
    _reason = [UILabel new];
    _reason.font = [UIFont systemFontOfSize:13];
    _reason.textColor = UIColor.secondaryLabelColor;
    _reason.textAlignment = NSTextAlignmentCenter;
    _reason.numberOfLines = 2;
    _reason.adjustsFontSizeToFitWidth = YES;
    _reason.minimumScaleFactor = 0.85;
    _enableLabel = [UILabel new];
    _enableLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _enableLabel.text = XRLL(@"启用");
    _pills = [NSMutableArray array];
    _clearButton = [self xrl_button:XRLL(@"全部标为已读") action:@selector(xrl_clearAll)];
    _testButton = [self xrl_button:XRLL(@"测试") action:@selector(xrl_test)];
    _enable = [UISwitch new];
    [_enable addTarget:self action:@selector(xrl_toggle) forControlEvents:UIControlEventValueChanged];
    for (UIView *v in @[_island, _title, _reason]) [_left addSubview:v];
    for (UIView *v in @[_enableLabel, _enable, _clearButton, _testButton]) [_right addSubview:v];
    [self.contentView addSubview:_left];
    [self.contentView addSubview:_right];

    CFNotificationCenterRef dc = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(dc, (__bridge const void *)self, XRLStatusUpdated, CFSTR(XRL_STATUS_UPDATED), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(dc, (__bridge const void *)self, XRLStatusPrefsChanged, CFSTR(XRL_PREFS_CHANGED), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    [self xrl_reload];
    return self;
}

- (UIButton *)xrl_button:(NSString *)title action:(SEL)action {
    UIButtonConfiguration *c = [UIButtonConfiguration grayButtonConfiguration];
    c.title = title;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    c.buttonSize = UIButtonConfigurationSizeSmall;
    c.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *a) {
        NSMutableDictionary *m = [a mutableCopy];
        m[NSFontAttributeName] = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        return m;
    };
    UIButton *b = [UIButton buttonWithConfiguration:c primaryAction:nil];
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)dealloc {
    [_keepAlive invalidate];
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), (__bridge const void *)self);
}

- (void)setCellEnabled:(BOOL)enabled {
    [super setCellEnabled:YES];
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    self.textLabel.text = nil;
}

// 在屏幕上时向 SpringBoard 要状态；SpringBoard 每次请求后关注 2 分钟，这里每 90 秒续一次（顺便走一下示意时钟）
- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_keepAlive invalidate];
    _keepAlive = nil;
    if (!self.window) return;
    [_lamp stop];   // 离开屏幕后 Core Animation 可能摘了动画，回来重建
    [self xrl_reload];
    XRLPost(XRL_STATUS_REQUEST);
    _keepAlive = [NSTimer scheduledTimerWithTimeInterval:90 repeats:YES block:^(NSTimer *t) { XRLPost(XRL_STATUS_REQUEST); }];
}

// 总开关（原来首页单独一行「启用 xrlens」）
- (void)xrl_toggle {
    XRLWritePref(kXRLEnabled, @(_enable.on), YES);
    XRLPost(XRL_STATUS_REQUEST);
}

- (void)xrl_clearAll {
    XRLPost(XRL_CLEAR_ALL);
}

- (void)xrl_test {
    XRLPost(XRL_TEST_NOTIFY);
}

// 首页的样式滑块改了：灯亮着就直接按新样式呼吸；灭着就演示几秒
- (void)xrl_styleChanged {
    if (![_status[@"state"] isEqualToString:@"lit"]) {
        _demoUntil = [NSDate dateWithTimeIntervalSinceNow:kStyleDemo];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((kStyleDemo + 0.05) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf xrl_reload]; });
    }
    [self xrl_reload];
}

#pragma mark - 内容

- (NSString *)xrl_reasonText:(NSDictionary *)s {
    NSString *r = s[@"reason"];
    if ([r isEqualToString:@"disabled"]) return XRLL(@"xrlens 已关闭");
    if ([r isEqualToString:@"none"]) return XRLL(@"没有未读通知");
    if ([r isEqualToString:@"quiet"]) {
        NSInteger m = [s[@"quietEnd"] integerValue];
        return [NSString stringWithFormat:XRLL(@"定时关闭中，%@ 恢复"), [NSString stringWithFormat:@"%ld:%02ld", (long)(m / 60), (long)(m % 60)]];
    }
    if ([r isEqualToString:@"focus"]) return XRLL(@"专注模式已开启，结束后恢复");
    if ([r isEqualToString:@"privacy"]) return XRLL(@"摄像头或麦克风正在使用，系统指示灯优先");
    if ([r isEqualToString:@"aperture"]) return XRLL(@"灵动岛正在显示其他内容");
    if ([r isEqualToString:@"screen"]) return XRLL(@"屏幕已关闭");
    return XRLL(@"暂时不显示");
}

// 示意灯：亮着用真实颜色，灭着刚改过样式时用四个分类色演示；样式（模式 / 速度 / 亮度 / 大小）读本地偏好，滑块一动就跟上
- (void)xrl_applyLampWithColors:(NSArray<NSString *> *)litColors {
    XRLPrefs *prefs = [XRLPrefs shared];
    [prefs reload];
    NSArray<NSString *> *colors = litColors;
    if (!colors.count && _demoUntil.timeIntervalSinceNow > 0) {
        colors = [prefs categoryPreviewColors];
    }
    double size = [prefs doubleForKey:kXRLSize fallback:XRL_SIZE_DEFAULT min:XRL_SIZE_MIN max:XRL_SIZE_MAX];
    _lamp.diameter = XRL_PRIVACY_DOT_DIAMETER * size * kScale;
    XRLCyclePlan *plan = colors.count ? [XRLCyclePlan planWithColors:colors
        mode:(XRLLampMode)[prefs integerForKey:kXRLMode fallback:XRLLampModeBreathe]
        period:[prefs doubleForKey:kXRLPeriod fallback:XRL_PERIOD_DEFAULT min:XRL_PERIOD_MIN max:XRL_PERIOD_MAX]
        brightness:[prefs doubleForKey:kXRLBrightness fallback:XRL_BRIGHTNESS_DEFAULT min:XRL_BRIGHTNESS_MIN max:XRL_BRIGHTNESS_MAX]] : nil;
    [_lamp applyPlan:plan];
    _lamp.layer.shadowColor = (plan ? XRLUIColorFromHex(plan.colors.firstObject) : UIColor.clearColor).CGColor;
}

- (void)xrl_reload {
    NSDictionary *s = [NSDictionary dictionaryWithContentsOfFile:XRL_STATUS_FILE];
    _status = [s isKindOfClass:[NSDictionary class]] ? s : nil;
    NSString *state = _status[@"state"];
    NSArray *apps = [_status[@"apps"] isKindOfClass:[NSArray class]] ? _status[@"apps"] : @[];
    BOOL lit = [state isEqualToString:@"lit"];
    NSString *title = XRLL(@"正在读取状态…"), *reason = @"";
    NSMutableArray<NSString *> *hexes = [NSMutableArray array];
    if (lit) {
        title = XRLL(@"正在亮灯");
        switch ((XRLLampSource)[_status[@"source"] integerValue]) {
            case XRLLampSourceCharging: reason = XRLL(@"充电中"); break;
            case XRLLampSourceFull: reason = XRLL(@"已充满"); break;
            case XRLLampSourceLowBattery: reason = XRLL(@"低电量"); break;
            default:
                reason = apps.count > 1 ? [NSString stringWithFormat:XRLL(@"%lu 个应用有未读通知，轮流显示"), (unsigned long)apps.count]
                                        : XRLL(@"1 个应用有未读通知");
        }
        for (NSDictionary *a in apps)
            if ([a isKindOfClass:[NSDictionary class]] && [a[@"c"] isKindOfClass:[NSString class]]) [hexes addObject:a[@"c"]];
        if (!hexes.count) [hexes addObject:@"#FF2D55"];
    } else if ([state isEqualToString:@"aside"]) {
        title = XRLL(@"暂时隐藏");
        reason = [self xrl_reasonText:_status];
    } else if (state) {
        title = XRLL(@"未亮灯");
        reason = [self xrl_reasonText:_status];
    }
    _enable.on = [XRLPrefs shared].enabled;   // xrl_applyLampWithColors 前面已 reload 过偏好也没关系，这里读的是最新值
    _title.text = title;
    _reason.text = reason;
    [self xrl_applyLampWithColors:hexes];

    for (UIView *v in _pills) [v removeFromSuperview];
    [_pills removeAllObjects];
    for (NSDictionary *a in apps) {
        if (![a isKindOfClass:[NSDictionary class]]) continue;
        UIView *pill = [UIView new];
        pill.backgroundColor = UIColor.tertiarySystemFillColor;
        pill.layer.cornerRadius = kPill / 2;
        UIView *d = [[UIView alloc] initWithFrame:CGRectMake(9, (kPill - 8) / 2, 8, 8)];
        d.layer.cornerRadius = 4;
        d.backgroundColor = XRLUIColorFromHex(a[@"c"]) ?: UIColor.systemGrayColor;
        UILabel *l = [UILabel new];
        l.font = [UIFont systemFontOfSize:13];
        l.textColor = UIColor.secondaryLabelColor;
        l.text = [NSString stringWithFormat:XRLL(@"%@ · %@ 条"), XRLAppName(a[@"b"]), a[@"n"]];
        [l sizeToFit];
        l.frame = CGRectMake(22, (kPill - l.bounds.size.height) / 2, l.bounds.size.width, l.bounds.size.height);
        pill.frame = CGRectMake(0, 0, CGRectGetMaxX(l.frame) + 10, kPill);
        [pill addSubview:d];
        [pill addSubview:l];
        [self.contentView addSubview:pill];
        [_pills addObject:pill];
    }
    _clearButton.enabled = apps.count > 0;
    [self setNeedsLayout];   // 高度只在 layoutSubviews 里按真实宽度算（初始化时宽度 / 边距都还是默认值，算了会和真实值来回打架）
}

#pragma mark - 布局

// 按宽度排版，返回需要的高度。两张卡一样宽一样高；App 标签在卡片下面
- (CGFloat)xrl_layoutForWidth:(CGFloat)w apply:(BOOL)apply {
    CGFloat pad = MAX(16, self.contentView.layoutMargins.left);
    CGFloat tw = floor((w - pad * 2 - kTileGap) / 2), inset = 14;
    CGFloat y = 4;
    if (apply) {
        _left.frame = CGRectMake(pad, y, tw, kTile);
        _right.frame = CGRectMake(pad + tw + kTileGap, y, tw, kTile);
        // 左卡：岛在上，状态在下，都居中
        CGFloat iw = MIN(kIslandWidth, tw - inset * 2);
        _island.frame = CGRectMake(round((tw - iw) / 2), 22, iw, kIslandHeight);
        _lamp.center = CGPointMake(iw / 2 + kDotOffset * iw / kIslandWidth, kIslandHeight / 2);
        CGFloat ty = CGRectGetMaxY(_island.frame) + 18;
        CGSize ts = [_title sizeThatFits:CGSizeMake(tw - inset * 2, CGFLOAT_MAX)];
        _title.frame = CGRectMake(inset, ty, tw - inset * 2, ts.height);
        CGSize rs = [_reason sizeThatFits:CGSizeMake(tw - inset * 2, CGFLOAT_MAX)];
        _reason.frame = CGRectMake(inset, CGRectGetMaxY(_title.frame) + 2, tw - inset * 2, MIN(rs.height, kTile - CGRectGetMaxY(_title.frame) - 12));
        // 右卡：「启用」+ 开关一行，下面两个按钮各占一行
        CGSize ss = _enable.intrinsicContentSize;
        _enable.frame = CGRectMake(tw - inset - ss.width, 16, ss.width, ss.height);
        [_enableLabel sizeToFit];
        _enableLabel.frame = CGRectMake(inset, round(16 + (ss.height - _enableLabel.bounds.size.height) / 2), _enableLabel.bounds.size.width, _enableLabel.bounds.size.height);
        CGFloat bh = 36, by = kTile - inset - bh * 2 - 8;
        _clearButton.frame = CGRectMake(inset, by, tw - inset * 2, bh);
        _testButton.frame = CGRectMake(inset, by + bh + 8, tw - inset * 2, bh);
    }
    y += kTile;
    if (_pills.count) {
        y += 12;
        CGFloat x = pad, inner = w - pad * 2;
        for (UIView *p in _pills) {
            CGFloat pw = MIN(p.bounds.size.width, inner);
            if (x > pad && x + pw > w - pad) { x = pad; y += kPill + 6; }
            if (apply) p.frame = CGRectMake(x, y, pw, kPill);
            x += pw + 6;
        }
        y += kPill;
    }
    y += 6;
    return ceil(y);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // 不要卡片底：只把系统画的背景层藏起来。不要改写 setBackgroundColor / setBackgroundConfiguration，两者互相调用会无限递归闪退
    self.backgroundView.hidden = YES;
    CGFloat w = self.contentView.bounds.size.width;
    [self xrl_layoutForWidth:w apply:YES];
    [self xrl_updateHeightForWidth:w];
}

// 高度变了：写回 specifier 的 height 再让列表重排这一行
- (void)xrl_updateHeightForWidth:(CGFloat)w {
    if (w < 200 || !self.window) return;
    CGFloat h = [self xrl_layoutForWidth:w apply:NO];
    PSSpecifier *spec = self.specifier;
    if (!spec || fabs(h - [[spec propertyForKey:@"height"] doubleValue]) < 0.5) return;
    [spec setProperty:@(h) forKey:@"height"];
    id target = spec.target;
    if ([target respondsToSelector:@selector(reloadSpecifier:animated:)]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [target reloadSpecifier:spec animated:NO]; });
    }
}

@end
