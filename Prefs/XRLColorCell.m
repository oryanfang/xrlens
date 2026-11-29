#import "XRLColorCell.h"
#import "XRLLocalize.h"
#import "XRLColor.h"
#import "XRLPrefs.h"
#import "XRLLampView.h"
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSListController.h>
#import <objc/runtime.h>

UIImage *XRLSwatchImage(NSString *hex, CGFloat diameter) {
    UIColor *color = XRLUIColorFromHex(hex);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(diameter, diameter)];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGRect rect = CGRectMake(0.5, 0.5, diameter - 1, diameter - 1);
        UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:rect];
        [color setFill];
        [path fill];
        // 细边：白色色块在浅色背景上也看得见
        [[UIColor.separatorColor colorWithAlphaComponent:0.6] setStroke];
        path.lineWidth = 1;
        [path stroke];
    }];
}

@implementation XRLColorCell {
    UIImageView *_swatch;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self) {
        _swatch = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
        self.accessoryView = _swatch;
        [self xrl_load:specifier];
    }
    return self;
}

- (void)setCellEnabled:(BOOL)enabled {
    [super setCellEnabled:YES];
    self.userInteractionEnabled = YES;
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    [self xrl_load:specifier];
}

- (void)xrl_load:(PSSpecifier *)specifier {
    if (!specifier) return;
    self.textLabel.text = specifier.name;
    self.textLabel.textColor = UIColor.labelColor;
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    id v = nil;
    if ([specifier.target respondsToSelector:@selector(readPreferenceValue:)]) v = [specifier.target readPreferenceValue:specifier];
    NSString *fallback = [specifier propertyForKey:@"default"];
    _swatch.image = XRLSwatchImage(XRLSanitizedHex(v, fallback), 24);
}

@end

#pragma mark - 取色器

@interface XRLColorPickSession : NSObject <UIColorPickerViewControllerDelegate, UIAdaptivePresentationControllerDelegate>
@property (nonatomic, weak) UIViewController *from;
@property (nonatomic, copy) void (^done)(NSString *hex);
@property (nonatomic) BOOL finished;
@end

static const void *kXRLSessionKey = &kXRLSessionKey;

@implementation XRLColorPickSession

- (void)xrl_finish:(UIColorPickerViewController *)picker {
    if (self.finished) return;
    self.finished = YES;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    [picker.selectedColor getRed:&r green:&g blue:&b alpha:&a];
    XRLRGB rgb = {r, g, b};
    NSString *hex = XRLHexFromRGB(rgb);   // 广色域颜色在这里被钳到 sRGB
    XRLParseHex(hex, &rgb);
    void (^done)(NSString *) = self.done;
    UIViewController *from = self.from;
    // 等取色器完全收起再弹提示 / 刷新
    dispatch_async(dispatch_get_main_queue(), ^{
        [[XRLPrefs shared] reload];   // 「允许所有颜色」可能刚改过
        if (XRLColorIsForbidden(rgb)) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:XRLL(@"这个颜色不能用")
                message:XRLL(@"它和系统摄像头 / 麦克风指示灯的颜色太像，容易混淆。换一个颜色吧。") preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:XRLL(@"好") style:UIAlertActionStyleCancel handler:nil]];
            [from presentViewController:alert animated:YES completion:nil];
            return;
        }
        if (done) done(hex);
    });
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    [self xrl_finish:picker];
}

// 下滑关闭取色器时不会走 DidFinish，这里补上
- (void)presentationControllerDidDismiss:(UIPresentationController *)presentationController {
    UIViewController *vc = presentationController.presentedViewController;
    if ([vc isKindOfClass:[UIColorPickerViewController class]]) [self xrl_finish:(UIColorPickerViewController *)vc];
}

@end

void XRLPickColor(UIViewController *from, NSString *initialHex, NSString *title, void (^done)(NSString *hex)) {
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.supportsAlpha = NO;
    picker.selectedColor = XRLUIColorFromHex(initialHex);
    picker.title = title;
    XRLColorPickSession *session = [XRLColorPickSession new];
    session.from = from;
    session.done = done;
    picker.delegate = session;
    objc_setAssociatedObject(picker, kXRLSessionKey, session, OBJC_ASSOCIATION_RETAIN_NONATOMIC);   // 跟着取色器一起释放
    [from presentViewController:picker animated:YES completion:nil];
    picker.presentationController.delegate = session;
}
