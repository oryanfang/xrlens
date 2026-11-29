// 把灯显示在灵动岛「里面」（系统隐私点的位置）。
//
// 为什么不能用普通窗口：
//   黑色胶囊在幕布场景（SBSystemApertureCurtainWindowScene）里，盖住任何窗口和普通子视图（真机验证）。
//   系统隐私点靠投影（_UIPortalView / CAPortalLayer）穿过胶囊显示。
// 这里照系统的结构自建一条链路（真机验证可行）：
//   源视图（含灯）→ 放在灵动岛场景、胶囊（SBSystemApertureContainerView）的父视图最底层，自己不可见
//   投影 A（源 = 源视图）→ 同一父视图里、胶囊之上
//   投影 B（源 = 投影 A）→ 幕布场景里、黑色胶囊（_SBSystemApertureMagiciansCurtainView）之上
#import <UIKit/UIKit.h>
#import "XRLLampView.h"

@interface XRLIslandHost : NSObject

@property (nonatomic, readonly) XRLLampView *lampView;

// 链路还在就直接返回 YES；不在（第一次、或系统重建了灵动岛视图）就重新搭。灵动岛视图还没准备好时返回 NO
- (BOOL)attach;

// 灯的位置：灵动岛默认 frame（屏幕坐标）和灯中心（屏幕坐标）
- (void)layoutWithIsland:(CGRect)island dotCenter:(CGPoint)center;

- (void)setVisible:(BOOL)visible;

// 灯用到的场景（灵动岛场景 + 幕布场景），AOD 下申请实时渲染用
- (NSArray<UIWindowScene *> *)scenes;

// 拆掉全部视图（关闭插件时），不留残留
- (void)teardown;

#if XRL_DEBUG || XRL_PROBE
// 调试：把两个投影往上每一层的隐藏 / 透明度状态写进日志
- (void)logChain:(NSString *)reason;
#endif

@end
