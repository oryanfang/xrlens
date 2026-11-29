#import "XRLAppColorCell.h"
#import "XRLColorCell.h"
#import "XRLLocalize.h"
#import "XRLPrefs.h"
#import "XRLAppInfo.h"
#import <Preferences/PSSpecifier.h>
#import <objc/message.h>

@implementation XRLAppColorCell {
    UIImageView *_swatch;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:reuseIdentifier specifier:specifier];
    if (self) {
        _swatch = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
        self.accessoryView = _swatch;
    }
    return self;
}

- (void)setCellEnabled:(BOOL)enabled {
    [super setCellEnabled:YES];
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    NSString *bundleID = [specifier propertyForKey:@"xrlBundle"];
    XRLPrefs *prefs = [XRLPrefs shared];
    BOOL custom = [prefs dictionaryForKey:kXRLAppColors][bundleID] != nil;
    self.textLabel.text = specifier.name;
    self.textLabel.textColor = UIColor.labelColor;
    self.detailTextLabel.text = custom ? XRLL(@"自定义") : XRLL(@"自动");
    self.detailTextLabel.textColor = custom ? UIColor.secondaryLabelColor : UIColor.tertiaryLabelColor;
    self.imageView.image = XRLSmallAppIcon(bundleID);
    self.selectionStyle = UITableViewCellSelectionStyleDefault;
    _swatch.image = XRLSwatchImage([prefs hexForBundle:bundleID], 24);
}

@end
