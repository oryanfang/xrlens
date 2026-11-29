#import "XRLArbiter.h"

static XRLLampSource XRLPickSource(XRLArbiterInput in) {
    if (in.quietActive) return XRLLampSourceNone;
    BOOL focusBlocks = in.focusActive && in.focusRule == XRLFocusRuleSuppress;
    if (in.hasUnread && !focusBlocks) return XRLLampSourceNotifications;
    if (in.lowBatteryLampOn && in.lowBattery && !in.charging) return XRLLampSourceLowBattery;
    if (in.chargeLampOn && in.charging) return in.batteryFull ? XRLLampSourceFull : XRLLampSourceCharging;
    return XRLLampSourceNone;
}

BOOL XRLQuietWindowContains(NSInteger start, NSInteger end, NSInteger now, NSInteger *next) {
    start = ((start % 1440) + 1440) % 1440;
    end = ((end % 1440) + 1440) % 1440;
    now = ((now % 1440) + 1440) % 1440;
    if (start == end) {
        if (next) *next = 1440;
        return YES;
    }
    BOOL inside = start < end ? (now >= start && now < end) : (now >= start || now < end);
    NSInteger target = inside ? end : start;
    NSInteger d = ((target - now) % 1440 + 1440) % 1440;
    if (next) *next = d ? d : 1440;
    return inside;
}

// 优先级（高 → 低）：
// 1. 未启用 / 屏幕断电 → 隐藏（AOD 照常显示）
// 2. 灵动岛不是静止形态 → 隐藏
// 3. 没有要显示的内容 → 隐藏
// 4. 隐私指示灯：占了首选侧就换到另一侧；两侧都占或位置未知 → 隐藏（系统指示灯永远优先）
XRLArbiterOutput XRLArbitrate(XRLArbiterInput in) {
    XRLArbiterOutput out = {NO, in.preferredSide == XRLLampSideLeft ? XRLLampSideLeft : XRLLampSideRight, XRLLampSourceNone};
    if (!in.enabled || in.display == XRLDisplayOff) return out;
    if (!in.apertureIdle) return out;

    XRLLampSource source = XRLPickSource(in);
    if (source == XRLLampSourceNone) return out;

    switch (in.privacy) {
        case XRLPrivacyNone:
            break;
        case XRLPrivacyRight:
            out.side = XRLLampSideLeft;
            break;
        case XRLPrivacyLeft:
            out.side = XRLLampSideRight;
            break;
        case XRLPrivacyBoth:
        case XRLPrivacyUnknown:
        default:
            return out;
    }
    out.visible = YES;
    out.source = source;
    return out;
}
