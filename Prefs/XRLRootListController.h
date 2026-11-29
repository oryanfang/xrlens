#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>

// 通用子页面：按 specifier 上的 plistName 加载 Resources/<plistName>.plist。
// 负责：本地化、xrlRequires 依赖显示、颜色行点按、关于页动作。
@interface XRLSubListController : PSListController
- (NSString *)xrl_plistName;
@end

// 设置首页（NSPrincipalClass）：加载 Root.plist
@interface XRLRootListController : XRLSubListController
@end

// 语言切换后重新加载导航栈里所有 xrlens 的页面
void XRLReloadAllPages(UINavigationController *nav);
