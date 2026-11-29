#import "XRLSliderCell.h"
#import "XRLLocalize.h"
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSListController.h>

@implementation XRLSliderCell {
    UILabel *_name;
    UILabel *_value;
    UISlider *_slider;
    NSLayoutConstraint *_nameWidth;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier specifier:specifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    UIFont *body = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _name = [UILabel new];
    _name.font = body;
    _value = [UILabel new];
    _value.font = [UIFont monospacedDigitSystemFontOfSize:body.pointSize weight:UIFontWeightRegular];
    _value.textColor = UIColor.secondaryLabelColor;
    _value.textAlignment = NSTextAlignmentRight;
    _slider = [UISlider new];
    [_slider addTarget:self action:@selector(xrl_moved) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(xrl_released)
      forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    for (UIView *v in @[_name, _value, _slider]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:v];
    }
    // 数值栏按最宽的值定宽，数字变化时滑块长度不跳
    NSDictionary *valueAttrs = @{NSFontAttributeName: _value.font};
    CGFloat secondsWidth = [[NSString stringWithFormat:XRLL(@"%.1f 秒"), 8.0] sizeWithAttributes:valueAttrs].width;
    CGFloat percentWidth = [@"100%" sizeWithAttributes:valueAttrs].width;
    CGFloat valueWidth = ceil(MAX(secondsWidth, percentWidth)) + 2;
    UILayoutGuide *m = self.contentView.layoutMarginsGuide;
    _nameWidth = [_name.widthAnchor constraintEqualToConstant:0];
    [NSLayoutConstraint activateConstraints:@[
        [_name.leadingAnchor constraintEqualToAnchor:m.leadingAnchor],
        [_name.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        _nameWidth,
        [_slider.leadingAnchor constraintEqualToAnchor:_name.trailingAnchor constant:12],
        [_slider.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_value.leadingAnchor constraintEqualToAnchor:_slider.trailingAnchor constant:10],
        [_value.trailingAnchor constraintEqualToAnchor:m.trailingAnchor],
        [_value.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
        [_value.widthAnchor constraintEqualToConstant:valueWidth],
    ]];
    [self xrl_load:specifier];
    return self;
}

// PSStaticTextCell 会被系统设成不可用（变灰），这里始终可用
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
    self.textLabel.text = nil;
    _name.text = specifier.name;

    NSDictionary *attrs = @{NSFontAttributeName: _name.font};
    NSUInteger chars = [[specifier propertyForKey:@"xrlNameChars"] unsignedIntegerValue];
    CGFloat own = [specifier.name ?: @"" sizeWithAttributes:attrs].width;
    CGFloat byChars = chars ? [[@"" stringByPaddingToLength:chars withString:@"国" startingAtIndex:0] sizeWithAttributes:attrs].width : 0;
    _nameWidth.constant = ceil(MAX(own, byChars));

    _slider.minimumValue = [[specifier propertyForKey:@"min"] floatValue];
    _slider.maximumValue = [[specifier propertyForKey:@"max"] floatValue] ?: 1;
    id v = nil;
    if ([specifier.target respondsToSelector:@selector(readPreferenceValue:)]) v = [specifier.target readPreferenceValue:specifier];
    if (![v respondsToSelector:@selector(floatValue)]) v = [specifier propertyForKey:@"default"];
    _slider.value = [v floatValue];
    [self xrl_updateValue];
}

- (BOOL)xrl_isSeconds {
    return [[self.specifier propertyForKey:@"xrlFormat"] isEqualToString:@"seconds"];
}

- (void)xrl_updateValue {
    float v = _slider.value;
    _value.text = [self xrl_isSeconds] ? [NSString stringWithFormat:XRLL(@"%.1f 秒"), v]
                                       : [NSString stringWithFormat:@"%.0f%%", v * 100];
}

- (void)xrl_moved {
    [self xrl_updateValue];
}

// 存值取整（秒到 0.1、百分比到 1%），不然拖回「100%」存进去的可能是 0.996
- (void)xrl_released {
    float step = [self xrl_isSeconds] ? 0.1f : 0.01f;
    float v = roundf(_slider.value / step) * step;
    _slider.value = MAX(_slider.minimumValue, MIN(_slider.maximumValue, v));
    [self xrl_updateValue];
    id target = self.specifier.target;
    if ([target respondsToSelector:@selector(setPreferenceValue:specifier:)]) [target setPreferenceValue:@(_slider.value) specifier:self.specifier];
}

@end
