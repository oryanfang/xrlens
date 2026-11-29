#import <Preferences/PSTableCell.h>

// 时间选择行（定时不亮的开始 / 结束）：右边一个紧凑的时间选择器，值存「当天分钟数」。
// plist：cell = PSStaticTextCell，cellClass = XRLTimeCell，key，default（分钟）
@interface XRLTimeCell : PSTableCell
@end
