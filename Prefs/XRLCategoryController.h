#import <Preferences/PSListController.h>

// 颜色页「按分类」：一个分类的详情页——改名字、改颜色、看里面的 App（左滑移出）、「添加应用」。删除分类在颜色页左滑。
// 「添加应用」进 XRLCategoryPickController：所有 App 打勾选择。
// 进来时 specifier 带 xrlCategoryID。分类存在偏好 categories 里（见 XRLKeys.h kXRLCategories）

// 分类存取（设置页共用）：读出来是可改的深拷贝；存回去会通知 SpringBoard
NSMutableArray<NSMutableDictionary *> *XRLLoadCategories(void);
void XRLSaveCategories(NSArray *categories);
// 显示用名字：用户起的 → 内置名字（信息 / 社交 / 邮件）→「未命名」
NSString *XRLCategoryDisplayName(NSDictionary *category);

// 把一个 App 放进 / 移出某个分类（移出时如果它是按 App Store 分类自动归进来的，记进 exclude，不再自动归回）
void XRLSetAppInCategory(NSString *bundleID, NSString *categoryID, BOOL inside);

@interface XRLCategoryController : PSListController
@end

@interface XRLCategoryPickController : PSListController
@property (nonatomic, copy) NSString *categoryID;
@end
