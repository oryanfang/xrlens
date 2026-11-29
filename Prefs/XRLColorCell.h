#import <Preferences/PSTableCell.h>
#import <UIKit/UIKit.h>

// 颜色行：名字在左，右边一个圆形色块。点按由所在的列表控制器处理（打开取色器）。
// plist：cell = PSStaticTextCell，cellClass = XRLColorCell，xrlColor = true，key / default（"#RRGGBB"）照常写
@interface XRLColorCell : PSTableCell
@end

// 圆形色块图（App 列表也用）
UIImage *XRLSwatchImage(NSString *hex, CGFloat diameter);

// 打开系统取色器；选好后检查禁色：禁色弹提示、不回调；合法就回调 "#RRGGBB"
void XRLPickColor(UIViewController *from, NSString *initialHex, NSString *title, void (^done)(NSString *hex));
