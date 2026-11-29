#import "XRLCategoryController.h"
#import "XRLColorCell.h"
#import "XRLAppInfo.h"
#import "XRLLocalize.h"
#import "XRLPrefs.h"
#import "XRLColor.h"
#import <Preferences/PSSpecifier.h>

@interface PSListController (XRLCategoryPrivate)
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
@end

NSMutableArray<NSMutableDictionary *> *XRLLoadCategories(void) {
    XRLPrefs *prefs = [XRLPrefs shared];
    [prefs reload];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *c in [prefs categories]) {
        NSMutableDictionary *m = [c mutableCopy];
        m[@"apps"] = [c[@"apps"] mutableCopy];
        m[@"exclude"] = [c[@"exclude"] mutableCopy];
        [out addObject:m];
    }
    return out;
}

void XRLSaveCategories(NSArray *categories) {
    XRLWritePref(kXRLCategories, categories, YES);
    [[XRLPrefs shared] reload];
}

NSString *XRLCategoryDisplayName(NSDictionary *category) {
    NSString *name = category[@"name"];
    if (name.length) return name;
    NSDictionary *builtin = @{@"messages": @"信息", @"social": @"社交", @"mail": @"邮件",
                              @"work": @"工作", @"shopping": @"购物", @"fun": @"娱乐"};
    NSString *b = builtin[category[@"id"]];
    return b ? XRLL(b) : XRLL(@"未命名");
}

void XRLSetAppInCategory(NSString *bundleID, NSString *categoryID, BOOL inside) {
    XRLPrefs *prefs = [XRLPrefs shared];
    [prefs reload];
    NSMutableArray *cats = XRLLoadCategories();
    if (inside) {
        for (NSMutableDictionary *c in cats) {
            [c[@"apps"] removeObject:bundleID];
            if ([c[@"id"] isEqualToString:categoryID]) { [c[@"apps"] addObject:bundleID]; [c[@"exclude"] removeObject:bundleID]; }
        }
    } else {
        for (NSMutableDictionary *c in cats) {
            if (![c[@"id"] isEqualToString:categoryID]) continue;
            [c[@"apps"] removeObject:bundleID];
            if (![c[@"exclude"] containsObject:bundleID]) [c[@"exclude"] addObject:bundleID];   // 不再按 App Store 分类自动归回来
        }
    }
    XRLSaveCategories(cats);
}

// 手机上能列出来的 App（收到过通知的在前）
static NSArray<NSString *> *XRLAllListedApps(NSArray **outSeen, NSArray **outOthers) {
    NSArray *seen, *others;
    XRLOrderedApps([[XRLPrefs shared] arrayForKey:kXRLSeenApps], nil, &seen, &others);
    if (outSeen) *outSeen = seen;
    if (outOthers) *outOthers = others;
    return [seen arrayByAddingObjectsFromArray:others];
}

#pragma mark - 分类详情

@implementation XRLCategoryController {
    NSString *_catID;
}

- (NSString *)xrl_categoryID {
    return _catID;
}

- (NSMutableDictionary *)xrl_find:(NSMutableArray *)cats {
    for (NSMutableDictionary *c in cats) if ([c[@"id"] isEqualToString:_catID]) return c;
    return nil;
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        _catID = [self.specifier propertyForKey:@"xrlCategoryID"];
        NSDictionary *cat = [self xrl_find:XRLLoadCategories()];
        self.title = cat ? XRLCategoryDisplayName(cat) : XRLL(@"分类");
        NSMutableArray *specs = [NSMutableArray array];
        if (!cat) { _specifiers = specs; return specs; }

        [specs addObject:[PSSpecifier emptyGroupSpecifier]];
        PSSpecifier *name = [PSSpecifier preferenceSpecifierNamed:XRLL(@"名称") target:self set:nil get:@selector(xrl_nameValue:) detail:nil cell:PSTitleValueCell edit:nil];
        [name setProperty:@"rename" forKey:@"xrlAction"];
        [specs addObject:name];
        PSSpecifier *color = [PSSpecifier preferenceSpecifierNamed:XRLL(@"颜色") target:self set:nil get:nil detail:nil cell:PSTitleValueCell edit:nil];
        [color setProperty:@"color" forKey:@"xrlAction"];
        [specs addObject:color];

        // 只列这个分类里的 App
        XRLPrefs *prefs = [XRLPrefs shared];
        NSMutableArray *mine = [NSMutableArray array];
        for (NSString *b in XRLAllListedApps(NULL, NULL)) if ([[prefs categoryIDForBundle:b] isEqualToString:_catID]) [mine addObject:b];
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:XRLL(@"应用")];
        [specs addObject:g];
        for (NSString *b in mine) {
            PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:XRLAppName(b) target:self set:nil get:@selector(xrl_autoValue:) detail:nil cell:PSTitleValueCell edit:nil];
            [s setProperty:b forKey:@"xrlBundle"];
            [specs addObject:s];
        }
        PSSpecifier *add = [PSSpecifier preferenceSpecifierNamed:XRLL(@"添加应用") target:self set:nil get:nil detail:nil cell:PSButtonCell edit:nil];
        [add setProperty:@"add" forKey:@"xrlAction"];
        [add setProperty:[[UIImage systemImageNamed:@"plus.circle.fill"] imageWithTintColor:UIColor.systemGreenColor renderingMode:UIImageRenderingModeAlwaysOriginal] forKey:@"iconImage"];
        [specs addObject:add];

        _specifiers = specs;
    }
    return _specifiers;
}

// 从「添加应用」回来时刷新
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_specifiers) [self reloadSpecifiers];
}

- (id)xrl_nameValue:(PSSpecifier *)spec {
    return XRLCategoryDisplayName([self xrl_find:XRLLoadCategories()] ?: @{});
}

- (id)xrl_autoValue:(PSSpecifier *)spec {
    return [[XRLPrefs shared] categoryIsAutomaticForBundle:[spec propertyForKey:@"xrlBundle"]] ? XRLL(@"自动") : @"";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    NSString *action = [spec propertyForKey:@"xrlAction"];
    NSString *bundleID = [spec propertyForKey:@"xrlBundle"];
    if (bundleID) {
        cell.imageView.image = XRLSmallAppIcon(bundleID);
        cell.detailTextLabel.textColor = UIColor.tertiaryLabelColor;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    }
    if ([action isEqualToString:@"color"]) {
        cell.accessoryView = [[UIImageView alloc] initWithImage:XRLSwatchImage([self xrl_find:XRLLoadCategories()][@"color"], 24)];
    }
    if (action) cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return [[self specifierAtIndexPath:indexPath] propertyForKey:@"xrlBundle"] != nil;
}

// 左滑移出这个分类
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    NSString *b = [spec propertyForKey:@"xrlBundle"];
    if (!b) return nil;
    __weak typeof(self) weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:XRLL(@"移出")
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            XRLSetAppInCategory(b, [weakSelf xrl_categoryID], NO);
            done(YES);
            [weakSelf removeSpecifier:spec animated:YES];
        }];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[remove]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    NSString *action = [spec propertyForKey:@"xrlAction"];
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!action) return;
    __weak typeof(self) weakSelf = self;
    if ([action isEqualToString:@"add"]) {
        XRLCategoryPickController *pick = [XRLCategoryPickController new];
        pick.categoryID = _catID;
        pick.title = XRLL(@"添加应用");
        [self pushController:pick animate:YES];
    } else if ([action isEqualToString:@"rename"]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:XRLL(@"分类名称") message:nil preferredStyle:UIAlertControllerStyleAlert];
        [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.text = [weakSelf xrl_nameValue:spec]; f.clearButtonMode = UITextFieldViewModeWhileEditing; }];
        [a addAction:[UIAlertAction actionWithTitle:XRLL(@"取消") style:UIAlertActionStyleCancel handler:nil]];
        [a addAction:[UIAlertAction actionWithTitle:XRLL(@"好") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
            NSString *t = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (!t.length) return;
            NSMutableArray *cats = XRLLoadCategories();
            [weakSelf xrl_find:cats][@"name"] = t;
            XRLSaveCategories(cats);
            weakSelf.title = t;
            [weakSelf reloadSpecifier:spec animated:NO];
        }]];
        [self presentViewController:a animated:YES completion:nil];
    } else if ([action isEqualToString:@"color"]) {
        XRLPickColor(self, [self xrl_find:XRLLoadCategories()][@"color"], [self xrl_nameValue:spec], ^(NSString *hex) {
            NSMutableArray *cats = XRLLoadCategories();
            [weakSelf xrl_find:cats][@"color"] = hex;
            XRLSaveCategories(cats);
            [weakSelf reloadSpecifier:spec animated:NO];
        });
    }
}

@end

#pragma mark - 添加应用（打勾选择）

@implementation XRLCategoryPickController

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSArray *seen, *others;
        XRLAllListedApps(&seen, &others);
        NSMutableArray *specs = [NSMutableArray array];
        void (^section)(NSString *, NSString *, NSArray *) = ^(NSString *title, NSString *footer, NSArray *bundles) {
            if (!bundles.count) return;
            PSSpecifier *g = [PSSpecifier groupSpecifierWithName:title];
            if (footer) [g setProperty:footer forKey:@"footerText"];
            [specs addObject:g];
            for (NSString *b in bundles) {
                PSSpecifier *s = [PSSpecifier preferenceSpecifierNamed:XRLAppName(b) target:self set:nil get:@selector(xrl_otherCategory:) detail:nil cell:PSTitleValueCell edit:nil];
                [s setProperty:b forKey:@"xrlBundle"];
                [specs addObject:s];
            }
        };
        section(XRLL(@"收到过通知的应用"), nil, seen);
        section(XRLL(@"其他应用"), nil, others);
        _specifiers = specs;
    }
    return _specifiers;
}

// 右边灰字：现在归在别的分类时写那个分类的名字
- (id)xrl_otherCategory:(PSSpecifier *)spec {
    NSString *cid = [[XRLPrefs shared] categoryIDForBundle:[spec propertyForKey:@"xrlBundle"]];
    if (!cid || [cid isEqualToString:self.categoryID]) return @"";
    for (NSDictionary *c in [[XRLPrefs shared] categories]) if ([c[@"id"] isEqualToString:cid]) return XRLCategoryDisplayName(c);
    return @"";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    NSString *b = [[self specifierAtIndexPath:indexPath] propertyForKey:@"xrlBundle"];
    if (b) {
        cell.imageView.image = XRLSmallAppIcon(b);
        cell.accessoryType = [[[XRLPrefs shared] categoryIDForBundle:b] isEqualToString:self.categoryID] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.detailTextLabel.textColor = UIColor.tertiaryLabelColor;
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    NSString *b = [spec propertyForKey:@"xrlBundle"];
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!b) return;
    BOOL inside = [[[XRLPrefs shared] categoryIDForBundle:b] isEqualToString:self.categoryID];
    XRLSetAppInCategory(b, self.categoryID, !inside);
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self reloadSpecifier:spec animated:NO];
}

@end
