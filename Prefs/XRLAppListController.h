#import <Preferences/PSListController.h>

// App 列表：每行 = 色块 + App 名称 + 开关（是否在「只对这些 App 亮灯」名单里）。点按一行给这个 App 单独设颜色。
// 数据来源：SpringBoard 记下的 seenApps（收到过通知的 App）∪ listedApps ∪ appColors 的键。
@interface XRLAppListController : PSListController
@end
