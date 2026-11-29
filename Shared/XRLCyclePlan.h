// 把「颜色列表 + 样式」算成一整段关键帧参数（纯数据，不碰 CALayer），XRLLampView 照着建 CAAnimation。
//
// 整个轮播是一段动画：N 种颜色 → N 个周期，duration = N × 周期，无限重复。
// 颜色用离散关键帧，在每个周期起点切换——呼吸时这一刻最暗，闪烁时上一周期已经灭了，所以看不出跳变。
// 这样 Core Animation 自己跑完全部轮播，主线程不需要被唤醒。
#import <Foundation/Foundation.h>
#import "XRLKeys.h"

// 呼吸最暗时 = 亮度 × 这个系数（不到 0，避免「完全灭了」被当成没通知）
#define XRL_BREATHE_FLOOR  0.08
// 闪烁每个周期亮的比例
#define XRL_BLINK_ON       0.15

@interface XRLCyclePlan : NSObject

// colors 为空返回 nil（不该亮）。period、brightness 会钳制到 XRLKeys.h 的范围
+ (instancetype)planWithColors:(NSArray<NSString *> *)hexColors mode:(XRLLampMode)mode
                        period:(double)period brightness:(double)brightness;

@property (nonatomic, readonly) XRLLampMode mode;
@property (nonatomic, readonly) double period;        // 单个周期（秒）
@property (nonatomic, readonly) double duration;      // 整段 = colors.count × period
@property (nonatomic, readonly) double brightness;

// 透明度：opacityAnimated = NO 时直接用 staticOpacity
@property (nonatomic, readonly) BOOL opacityAnimated;
@property (nonatomic, readonly) BOOL opacityDiscrete;   // 闪烁 = YES（方波）
@property (nonatomic, readonly) double staticOpacity;
@property (nonatomic, readonly) NSArray<NSNumber *> *opacityValues;
// 连续模式：count == values.count；离散模式：count == values.count + 1（Core Animation 的离散关键帧约定）
@property (nonatomic, readonly) NSArray<NSNumber *> *opacityKeyTimes;

// 颜色：colorAnimated = NO 时只用 colors.firstObject
@property (nonatomic, readonly) NSArray<NSString *> *colors;
@property (nonatomic, readonly) BOOL colorAnimated;
@property (nonatomic, readonly) NSArray<NSNumber *> *colorKeyTimes;   // 离散，count == colors.count + 1

@end
