// 从 App 图标取主色（UIKit，SpringBoard 和设置页共用；Mac 单测不编这个文件，算法本身在 XRLColor 里测）
#import <Foundation/Foundation.h>

// 取不到图标或图标是单色时返回 nil。结果缓存（同一个 App 只算一次）。只在主线程调
NSString *XRLIconHexForBundle(NSString *bundleID);

// App Store 分类号（6005 社交网络等）；系统 App / 取不到 → nil。可以在任意线程调
NSNumber *XRLAppStoreGenreForBundle(NSString *bundleID);

#if XRL_DEBUG
// 调试：图标尺寸、不透明 / 鲜艳像素比例
NSString *XRLIconDebugInfo(NSString *bundleID);
#endif
