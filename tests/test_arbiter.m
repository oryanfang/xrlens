#import "XRLTest.h"
#import "XRLArbiter.h"

static XRLArbiterInput base(void) {
    XRLArbiterInput in = {0};
    in.enabled = YES;
    in.display = XRLDisplayOn;
    in.apertureIdle = YES;
    in.hasUnread = YES;
    in.preferredSide = XRLLampSideRight;
    return in;
}

void test_arbiter(void) {
    XRLArbiterOutput o = XRLArbitrate(base());
    XRLExpect(o.visible && o.side == XRLLampSideRight && o.source == XRLLampSourceNotifications);

    XRLArbiterInput in = base(); in.enabled = NO;
    XRLExpect(!XRLArbitrate(in).visible, "未启用");
    in = base(); in.display = XRLDisplayOff;
    XRLExpect(!XRLArbitrate(in).visible, "熄屏");
    in = base(); in.display = XRLDisplayAOD;
    XRLExpect(XRLArbitrate(in).visible, "AOD 下照常显示");
    in = base(); in.apertureIdle = NO;
    XRLExpect(!XRLArbitrate(in).visible, "灵动岛非静止");
    in = base(); in.hasUnread = NO;
    XRLExpect(!XRLArbitrate(in).visible, "没内容");

    // 隐私让位
    in = base(); in.privacy = XRLPrivacyRight;
    o = XRLArbitrate(in);
    XRLExpect(o.visible && o.side == XRLLampSideLeft, "右侧被占 → 左侧");
    in = base(); in.preferredSide = XRLLampSideLeft; in.privacy = XRLPrivacyLeft;
    o = XRLArbitrate(in);
    XRLExpect(o.visible && o.side == XRLLampSideRight, "左侧被占 → 右侧");
    in = base(); in.privacy = XRLPrivacyLeft;
    o = XRLArbitrate(in);
    XRLExpect(o.visible && o.side == XRLLampSideRight, "另一侧被占不动");
    in = base(); in.privacy = XRLPrivacyBoth;
    XRLExpect(!XRLArbitrate(in).visible, "两侧都占 → 隐藏");
    in = base(); in.privacy = XRLPrivacyUnknown;
    XRLExpect(!XRLArbitrate(in).visible, "位置未知 → 隐藏");

    // 来源优先级
    NSInteger next = 0;
    XRLExpect(XRLQuietWindowContains(23 * 60, 7 * 60, 23 * 60 + 30, &next) && next == 7 * 60 + 30, "23:30 在 23–7 内，%ld", (long)next);
    XRLExpect(XRLQuietWindowContains(23 * 60, 7 * 60, 6 * 60 + 59, &next) && next == 1);
    XRLExpect(!XRLQuietWindowContains(23 * 60, 7 * 60, 7 * 60, &next) && next == 16 * 60, "7:00 刚好结束");
    XRLExpect(!XRLQuietWindowContains(23 * 60, 7 * 60, 12 * 60, &next) && next == 11 * 60);
    XRLExpect(XRLQuietWindowContains(9 * 60, 17 * 60, 9 * 60, &next) && next == 8 * 60, "不跨午夜");
    XRLExpect(XRLQuietWindowContains(0, 0, 100, NULL), "开始 = 结束：全天");
    in = base(); in.quietActive = YES; in.chargeLampOn = YES; in.charging = YES;
    XRLExpect(!XRLArbitrate(in).visible, "定时不亮：通知、充电都不亮");
    in = base(); in.focusActive = YES; in.focusRule = XRLFocusRuleSuppress;
    XRLExpect(!XRLArbitrate(in).visible, "专注不亮");
    in.focusRule = XRLFocusRuleKeepLit;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceNotifications, "专注照常亮");
    in = base(); in.focusActive = YES; in.focusRule = XRLFocusRuleSuppress;
    in.chargeLampOn = YES; in.charging = YES;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceCharging, "专注挡住通知，充电灯照常");

    in = base(); in.hasUnread = NO; in.lowBatteryLampOn = YES; in.lowBattery = YES;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceLowBattery);
    in.charging = YES;
    XRLExpect(!XRLArbitrate(in).visible, "充电中不报低电量，充电灯没开");
    in.chargeLampOn = YES;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceCharging);
    in.batteryFull = YES;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceFull);
    in = base(); in.lowBatteryLampOn = YES; in.lowBattery = YES;
    XRLExpect(XRLArbitrate(in).source == XRLLampSourceNotifications, "通知优先于低电量");
}
