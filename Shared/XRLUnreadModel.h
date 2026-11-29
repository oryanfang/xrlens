// 未读模型：记录每个 App 还有哪些通知没看。纯 Foundation，只在主线程用（Notifications.x 负责切回主线程）。
#import <Foundation/Foundation.h>

@interface XRLUnreadModel : NSObject

// 有未读的 App，按「最近一次到达」从早到晚排（轮播就按这个顺序）
@property (nonatomic, readonly) NSArray<NSString *> *activeBundles;
@property (nonatomic, readonly) BOOL hasUnread;

// 返回值：activeBundles 是否变化（没变就不用重建动画）
- (BOOL)addNotification:(NSString *)notificationID bundle:(NSString *)bundleID;
- (BOOL)removeNotification:(NSString *)notificationID bundle:(NSString *)bundleID;
- (BOOL)clearBundle:(NSString *)bundleID;
- (BOOL)clearAll;

// 「打开 App 视为已读」：把这个 App 现有的未读标成已读。通知还留在通知中心，
// 之后同一条再 post（注销后系统会把现存通知重新 post 一遍）也不再算未读；被 withdraw 时才忘掉
- (BOOL)markBundleRead:(NSString *)bundleID;
// 已读记录，用于跨注销保存：{bundleID: [notificationID]}
@property (nonatomic, readonly) NSDictionary<NSString *, NSArray<NSString *> *> *readSnapshot;
- (void)restoreRead:(NSDictionary *)snapshot;

- (NSUInteger)countForBundle:(NSString *)bundleID;

@end
