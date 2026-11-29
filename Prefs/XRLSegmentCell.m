#import "XRLSegmentCell.h"
#import "XRLLocalize.h"
#import <Preferences/PSSpecifier.h>
#import <Preferences/PSListController.h>

static const CGFloat kInsetX = 12, kInsetY = 6;   // 分段离格子边缘的距离：分段高约 28pt，接近系统设置里常见的尺寸

@implementation XRLSegmentCell {
    UISegmentedControl *_seg;
    NSArray *_values;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:reuseIdentifier specifier:specifier];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _seg = [UISegmentedControl new];
    [_seg setTitleTextAttributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13 weight:UIFontWeightRegular]} forState:UIControlStateNormal];
    [_seg addTarget:self action:@selector(xrl_changed) forControlEvents:UIControlEventValueChanged];
    [self.contentView addSubview:_seg];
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
    _values = [specifier propertyForKey:@"validValues"];
    NSArray *titles = [specifier propertyForKey:@"validTitles"];
    if (_seg.numberOfSegments != (NSInteger)titles.count) {
        [_seg removeAllSegments];
        [titles enumerateObjectsUsingBlock:^(NSString *t, NSUInteger i, BOOL *stop) { [self->_seg insertSegmentWithTitle:XRLL(t) atIndex:i animated:NO]; }];
    } else {
        [titles enumerateObjectsUsingBlock:^(NSString *t, NSUInteger i, BOOL *stop) { [self->_seg setTitle:XRLL(t) forSegmentAtIndex:i]; }];
    }
    id v = nil;
    if ([specifier.target respondsToSelector:@selector(readPreferenceValue:)]) v = [specifier.target readPreferenceValue:specifier];
    if (!v) v = [specifier propertyForKey:@"default"];
    NSUInteger idx = [_values indexOfObject:v];
    _seg.selectedSegmentIndex = idx == NSNotFound ? 0 : (NSInteger)idx;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect b = self.contentView.bounds;
    _seg.frame = CGRectMake(kInsetX, kInsetY, b.size.width - kInsetX * 2, b.size.height - kInsetY * 2);
}

- (void)xrl_changed {
    NSInteger i = _seg.selectedSegmentIndex;
    if (i < 0 || i >= (NSInteger)_values.count) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    id target = self.specifier.target;
    if ([target respondsToSelector:@selector(setPreferenceValue:specifier:)]) [target setPreferenceValue:_values[i] specifier:self.specifier];
}

@end
