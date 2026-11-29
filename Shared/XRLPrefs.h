#import <Foundation/Foundation.h>
#import "XRLKeys.h"

// 偏好快照：reload 时整体换一份不可变字典，读的时候不加锁。
// 只用 CFPreferences（纯 Foundation），Mac 单测也能编译。
@interface XRLPrefs : NSObject

+ (instancetype)shared;

- (void)reload;

- (BOOL)boolForKey:(NSString *)key fallback:(BOOL)fallback;
// 读数值并钳制到 [min, max]
- (double)doubleForKey:(NSString *)key fallback:(double)fallback min:(double)min max:(double)max;
- (NSInteger)integerForKey:(NSString *)key fallback:(NSInteger)fallback;
- (NSString *)stringForKey:(NSString *)key;
- (NSArray *)arrayForKey:(NSString *)key;
- (NSDictionary *)dictionaryForKey:(NSString *)key;
- (id)objectForKey:(NSString *)key;

@property (nonatomic, readonly) BOOL enabled;

// 分类（不含「其他」）：每项 {id, name?, color（已校验）, apps, genres, exclude}。没自定义过时是内置六类
- (NSArray<NSDictionary *> *)categories;
// App Store 分类号来源（Tweak / 设置页各自设，读 LSApplicationProxy）。系统 App 没有 → nil
@property (atomic, copy) NSNumber *(^genreProvider)(NSString *bundleID);
// 这个 App 归在哪个分类（id）；nil = 其他
- (NSString *)categoryIDForBundle:(NSString *)bundleID;
// 归类是不是靠 App Store 分类自动来的（不是手选的）
- (BOOL)categoryIsAutomaticForBundle:(NSString *)bundleID;
// 「其他」的颜色（没归进任何分类的 App）
- (NSString *)otherColor;
// 预览用：各分类颜色 + 其他
- (NSArray<NSString *> *)categoryPreviewColors;
// 图标主色来源（Tweak / 设置页各自设：取图标 → XRLDominantHexFromRGBA）。nil 或返回 nil = 没有
@property (atomic, copy) NSString *(^iconColorProvider)(NSString *bundleID);
// 某个 App 最终用的颜色：单独设的 → （颜色来源 = 图标时）图标主色（禁色会被推开）→ 分类色
- (NSString *)hexForBundle:(NSString *)bundleID;

// 这个 App 的通知会不会亮灯（「只对这些 App 亮灯」名单）
- (BOOL)lampAllowedForBundle:(NSString *)bundleID;
// 有未读的 App（按到达顺序）→ 轮播颜色：先按名单过滤，再取每个 App 的颜色
- (NSArray<NSString *> *)lampColorsForBundles:(NSArray<NSString *> *)bundles;

// 测试用：直接塞一份偏好
- (void)setValuesForTesting:(NSDictionary *)values;

@end

// 写一个偏好并立即同步、通知 SpringBoard（设置页的自定义 cell、SpringBoard 写 seenApps 用）
void XRLWritePref(NSString *key, id value, BOOL notify);
