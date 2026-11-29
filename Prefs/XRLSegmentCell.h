#import <Preferences/PSTableCell.h>

// 整行宽的分段选择（像系统设置里「开关一行 + 下面一行分段」）：[ 呼吸 | 闪烁 | 常亮 ]，点选即生效
// plist：cell = PSStaticTextCell，cellClass = XRLSegmentCell，key / defaults / PostNotification / default 照常写；
//        validValues / validTitles 是选项；height 写 48。名称放在上面一行（make_plists.py 里的 value()）
@interface XRLSegmentCell : PSTableCell
@end
