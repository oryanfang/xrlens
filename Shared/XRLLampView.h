// 灯本身：一个圆形 CALayer，按 XRLCyclePlan 建 Core Animation 动画。
// 只用公开 API；SpringBoard 里的灯窗口和设置页的内联预览共用。
#import <UIKit/UIKit.h>
#import "XRLCyclePlan.h"

@interface XRLLampView : UIView

// 圆点直径（pt），圆点在视图中居中
@property (nonatomic) CGFloat diameter;

// 应用一个计划（nil = 熄灭）。和当前计划等价时不重建，避免相位跳变
- (void)applyPlan:(XRLCyclePlan *)plan;

// 停止并清空所有动画（熄屏 / 关闭时调用，不保留暂停态）
- (void)stop;

@property (nonatomic, readonly) XRLCyclePlan *currentPlan;

@end

UIColor *XRLUIColorFromHex(NSString *hex);
