#import "XRLAppListController.h"
#import "XRLColorCell.h"
#import "XRLAppInfo.h"
#import "XRLLocalize.h"
#import "XRLPrefs.h"
#import "XRLColor.h"
#import <Preferences/PSSpecifier.h>
#import <objc/message.h>

@interface PSListController (XRLAppPrivate)
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
@end

static NSString *const kXRLBundleProp = @"xrlBundle";

@implementation XRLAppListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        self.title = XRLL(@"选择应用");
        XRLPrefs *prefs = [XRLPrefs shared];
        [prefs reload];
        NSMutableOrderedSet *bundles = [NSMutableOrderedSet orderedSet];
        for (id b in [prefs arrayForKey:kXRLSeenApps]) if ([b isKindOfClass:[NSString class]]) [bundles addObject:b];
        for (id b in [prefs arrayForKey:kXRLListedApps]) if ([b isKindOfClass:[NSString class]]) [bundles addObject:b];
        for (id b in [prefs dictionaryForKey:kXRLAppColors]) if ([b isKindOfClass:[NSString class]]) [bundles addObject:b];
        NSArray *sorted = [bundles.array sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            return [XRLAppName(a) localizedStandardCompare:XRLAppName(b)];
        }];

        NSMutableArray *specs = [NSMutableArray array];
        PSSpecifier *group = [PSSpecifier emptyGroupSpecifier];
        if (!sorted.count) [group setProperty:XRLL(@"收到过通知的应用会显示在这里。") forKey:@"footerText"];
        [specs addObject:group];
        for (NSString *bundleID in sorted) {
            PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:XRLAppName(bundleID) target:self
                                                               set:@selector(xrl_setListed:specifier:) get:@selector(xrl_listed:)
                                                            detail:nil cell:PSSwitchCell edit:nil];
            [s setProperty:bundleID forKey:kXRLBundleProp];
            [s setProperty:bundleID forKey:@"id"];
            [specs addObject:s];
        }
        _specifiers = specs;
    }
    return _specifiers;
}

- (id)xrl_listed:(PSSpecifier *)specifier {
    NSString *bundleID = [specifier propertyForKey:kXRLBundleProp];
    return @([[[XRLPrefs shared] arrayForKey:kXRLListedApps] containsObject:bundleID]);
}

- (void)xrl_setListed:(id)value specifier:(PSSpecifier *)specifier {
    NSString *bundleID = [specifier propertyForKey:kXRLBundleProp];
    NSMutableArray *list = [[[XRLPrefs shared] arrayForKey:kXRLListedApps] mutableCopy] ?: [NSMutableArray array];
    [list removeObject:bundleID];
    if ([value boolValue]) [list addObject:bundleID];
    XRLWritePref(kXRLListedApps, list, YES);
    [[XRLPrefs shared] reload];
}

- (NSString *)xrl_hexForBundle:(NSString *)bundleID {
    return [[XRLPrefs shared] hexForBundle:bundleID];   // 和灯用的同一套：单独设的 → 图标主色 → 分类色
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    NSString *bundleID = [[self specifierAtIndexPath:indexPath] propertyForKey:kXRLBundleProp];
    if (bundleID) {
        cell.imageView.image = XRLSwatchImage([self xrl_hexForBundle:bundleID], 20);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return cell;
}

@end
