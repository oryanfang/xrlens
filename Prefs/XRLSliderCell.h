#import <Preferences/PSTableCell.h>

// 单行滑块：  名称  ━━━━━○━━━━━━  数值
// plist：cell = PSStaticTextCell，cellClass = XRLSliderCell，key / defaults / PostNotification / default / min / max 照常写；
//        xrlFormat = percent（0.8 → 80%）或 seconds（3 → 3.0 秒）；xrlNameChars = 名称栏宽度（按汉字个数，同组写成一样才对齐）
// 拖动时只更新数字，松手才保存（避免拖动中不停通知 SpringBoard）
@interface XRLSliderCell : PSTableCell
@end
