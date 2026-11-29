#import <Preferences/PSTableCell.h>

// 首页状态卡：灯现在亮没亮、为什么，哪些 App 有未读（颜色 + 条数），「全部熄灯」「测试一下」两个按钮。
// 显示时发 XRL_STATUS_REQUEST，SpringBoard 写 XRL_STATUS_FILE 后发 XRL_STATUS_UPDATED，这里读文件刷新（只在设置页开着时有往来）。
// plist：cell = PSStaticTextCell，cellClass = XRLStatusCell（高度自己算）
@interface XRLStatusCell : PSTableCell
@end
