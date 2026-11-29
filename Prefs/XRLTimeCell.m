#import "XRLTimeCell.h"
#import "XRLPrefs.h"
#import <Preferences/PSSpecifier.h>

@implementation XRLTimeCell {
    UIDatePicker *_picker;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier specifier:specifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _picker = [UIDatePicker new];
    _picker.datePickerMode = UIDatePickerModeTime;
    _picker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    _picker.minuteInterval = 5;
    [_picker addTarget:self action:@selector(xrl_changed) forControlEvents:UIControlEventValueChanged];
    [_picker sizeToFit];
    self.accessoryView = _picker;
    return self;
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    [super refreshCellContentsWithSpecifier:specifier];
    XRLPrefs *prefs = [XRLPrefs shared];
    [prefs reload];
    NSInteger m = [prefs integerForKey:[specifier propertyForKey:@"key"] fallback:[[specifier propertyForKey:@"default"] integerValue]];
    m = ((m % 1440) + 1440) % 1440;
    NSDateComponents *c = [NSDateComponents new];
    c.hour = m / 60;
    c.minute = m % 60;
    NSDate *d = [NSCalendar.currentCalendar dateFromComponents:c];
    if (d) _picker.date = d;
}

- (void)xrl_changed {
    NSDateComponents *c = [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitMinute fromDate:_picker.date];
    NSString *key = [self.specifier propertyForKey:@"key"];
    if (key) XRLWritePref(key, @(c.hour * 60 + c.minute), YES);
}

@end
