#import <Preferences/PSTableCell.h>

// 颜色页「按 App」时的一行：App 图标 + 名字 + 「自动 / 已改」+ 最终颜色色块。点按由 XRLSubListController 处理（改色 / 恢复自动）
// specifier 属性：xrlBundle = bundleID
@interface XRLAppColorCell : PSTableCell
@end
