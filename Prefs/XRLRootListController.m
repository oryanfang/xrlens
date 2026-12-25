#import "XRLRootListController.h"
#import "XRLLampView.h"
#import "XRLAppListController.h"
#import "XRLColorCell.h"
#import "XRLLocalize.h"
#import "XRLKeys.h"
#import "XRLPrefs.h"
#import "XRLColor.h"
#import "XRLIconColor.h"
#import "XRLAppInfo.h"
#import "XRLAppColorCell.h"
#import "XRLCategoryController.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

NSInteger gXRLPrefsLanguage = -1;

// 公开仓库：反馈（Issues）和检查更新（Releases）
static NSString *const kXRLRepo = @"oryanfang/xrlens";
// 经软件源里的跳转页打开，换邀请链接时只改那一页，不用发新版
static NSString *const kXRLDiscordURL = @"https://oryanfang.github.io/repo/discord/";

@interface PSListController (XRLPrivate)
- (id)readPreferenceValue:(PSSpecifier *)specifier;
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier;
- (PSSpecifier *)specifierAtIndexPath:(NSIndexPath *)indexPath;
@end

void XRLReloadAllPages(UINavigationController *nav) {
    for (UIViewController *vc in nav.viewControllers) {
        if ([vc isKindOfClass:[XRLSubListController class]] || [vc isKindOfClass:[XRLAppListController class]])
            [(PSListController *)vc reloadSpecifiers];
    }
}

// "1.2.10" > "1.2.9"；前面的 v 忽略
static BOOL XRLVersionNewer(NSString *latest, NSString *installed) {
    NSString *(^strip)(NSString *) = ^NSString *(NSString *s) { return [s hasPrefix:@"v"] || [s hasPrefix:@"V"] ? [s substringFromIndex:1] : s; };
    return [strip(latest) compare:strip(installed) options:NSNumericSearch] == NSOrderedDescending;
}

// 颜色行当前的值（无效或禁色时用 plist 里的默认色）
static NSString *XRLSanitizedHexForSpecifier(PSListController *list, PSSpecifier *spec) {
    return XRLSanitizedHex([list readPreferenceValue:spec], [spec propertyForKey:@"default"]);
}

// 首页图标：和 xrkit / xrhea 一套的风格——深蓝灰渐变圆角底 + 浅灰细线 SF Symbol + 右上角一颗青绿发光点
static UIImage *XRLSettingsIcon(NSString *symbol) {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightLight];
    UIColor *glyphColor = [UIColor colorWithRed:0.85 green:0.87 blue:0.89 alpha:1];
    UIImage *glyph = [[UIImage systemImageNamed:symbol withConfiguration:cfg] imageWithTintColor:glyphColor renderingMode:UIImageRenderingModeAlwaysOriginal];
    CGSize size = CGSizeMake(29, 29);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        UIBezierPath *tile = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:6.5];
        CGContextSaveGState(c);
        [tile addClip];
        NSArray *colors = @[(id)[UIColor colorWithRed:0.12 green:0.16 blue:0.20 alpha:1].CGColor,
                            (id)[UIColor colorWithRed:0.04 green:0.06 blue:0.08 alpha:1].CGColor];
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef g = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(size.width, size.height), 0);
        CGGradientRelease(g);
        CGColorSpaceRelease(space);
        CGContextRestoreGState(c);
        // 浅色模式下深色方块要一圈细边才不发闷
        [[UIColor colorWithWhite:1 alpha:0.08] setStroke];
        tile.lineWidth = 0.5;
        [tile stroke];
        if (glyph) {
            CGSize gs = glyph.size;
            [glyph drawInRect:CGRectMake((size.width - gs.width) / 2, (size.height - gs.height) / 2 + 0.5, gs.width, gs.height)];
        }
        UIColor *cyan = [UIColor colorWithRed:0.20 green:0.85 blue:0.90 alpha:1];
        CGContextSetShadowWithColor(c, CGSizeZero, 2.5, cyan.CGColor);
        [cyan setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(size.width - 8, 3.5, 4.2, 4.2)] fill];
    }];
}

@implementation XRLSubListController {
    NSArray<PSSpecifier *> *_allSpecifiers;   // 包括因 xrlRequires 暂时隐藏的
    NSString *_newVersion;
    NSURL *_updateURL;
}

- (NSString *)xrl_plistName {
    return [self.specifier propertyForKey:@"plistName"];
}

- (NSArray *)specifiers {
    if (!_specifiers) {
        NSString *plist = [self xrl_plistName];
        _allSpecifiers = plist ? [self loadSpecifiersFromPlistName:plist target:self] : @[];
        XRLLocalizeSpecifiers(_allSpecifiers);
        if (self.title.length) self.title = XRLL(self.title);
        for (PSSpecifier *spec in _allSpecifiers) {
            NSString *symbol = [spec propertyForKey:@"xrlIcon"];
            if (symbol) [spec setProperty:XRLSettingsIcon(symbol) forKey:@"iconImage"];
        }
        [[XRLPrefs shared] reload];   // 取图标颜色 / App Store 分类的函数由 XRLIconColor.m 加载时设好，和 SpringBoard 一致
        NSMutableArray *visible = [NSMutableArray array];
        for (PSSpecifier *spec in _allSpecifiers) {
            NSString *requires = [spec propertyForKey:@"xrlRequires"];
            if (requires && ![self xrl_requirementMet:requires]) continue;
            if ([[spec propertyForKey:@"xrlAppColors"] boolValue]) { [visible addObjectsFromArray:[self xrl_appColorSpecifiers]]; continue; }
            if ([[spec propertyForKey:@"xrlCategories"] boolValue]) { [visible addObjectsFromArray:[self xrl_categorySpecifiers]]; continue; }
            if ([[spec propertyForKey:@"xrlAddCategory"] boolValue])
                [spec setProperty:[[UIImage systemImageNamed:@"plus.circle.fill"] imageWithTintColor:UIColor.systemGreenColor renderingMode:UIImageRenderingModeAlwaysOriginal] forKey:@"iconImage"];
            [visible addObject:spec];
        }
        _specifiers = visible;
    }
    return _specifiers;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if ([self xrl_versionSpecifier]) [self xrl_checkUpdate];
}

// xrlRequires：「key」= 开关打开时显示；「key=值」= 那个偏好等于这个值时显示
- (BOOL)xrl_requirementMet:(NSString *)requires {
    NSArray *kv = [requires componentsSeparatedByString:@"="];
    if (kv.count < 2) return [self xrl_boolForKey:requires];
    for (PSSpecifier *spec in _allSpecifiers) {
        if ([[spec propertyForKey:@"key"] isEqualToString:kv[0]]) return [[[self readPreferenceValue:spec] description] isEqualToString:kv[1]];
    }
    return NO;
}

// 「按 App」时的 App 颜色行：收到过通知的在前，其余 App 在后，各自按名字排
- (NSArray<PSSpecifier *> *)xrl_appColorSpecifiers {
    XRLPrefs *prefs = [XRLPrefs shared];
    NSArray *seen, *others;
    XRLOrderedApps([prefs arrayForKey:kXRLSeenApps], [prefs dictionaryForKey:kXRLAppColors].allKeys, &seen, &others);
    NSMutableArray *specs = [NSMutableArray array];
    void (^section)(NSString *, NSString *, NSArray *) = ^(NSString *title, NSString *footer, NSArray *bundles) {
        if (!bundles.count) return;
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:title];
        if (footer) [g setProperty:footer forKey:@"footerText"];
        [specs addObject:g];
        for (NSString *b in bundles) {
            PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:XRLAppName(b) target:self set:nil get:nil detail:nil cell:PSStaticTextCell edit:nil];
            [row setProperty:XRLAppColorCell.class forKey:@"cellClass"];
            [row setProperty:b forKey:@"xrlBundle"];
            [row setProperty:@52 forKey:@"height"];
            [specs addObject:row];
        }
    };
    section(XRLL(@"收到过通知的应用"), nil, seen);
    section(XRLL(@"其他应用"), nil, others);
    return specs;
}

// 「按分类」时的分类行：色块 + 名字 + 「N 个」，点进去是 XRLCategoryController；后面跟着 plist 里的「其他」和「添加分类」
- (NSArray<PSSpecifier *> *)xrl_categorySpecifiers {
    NSArray *seen, *others;
    XRLOrderedApps([[XRLPrefs shared] arrayForKey:kXRLSeenApps], nil, &seen, &others);
    // 每个分类实际有几个 App（手选的 + 按 App Store 分类自动归进来的）
    NSCountedSet *counts = [NSCountedSet set];
    for (NSString *b in [seen arrayByAddingObjectsFromArray:others]) { NSString *cid = [[XRLPrefs shared] categoryIDForBundle:b]; if (cid) [counts addObject:cid]; }
    NSMutableArray *specs = [NSMutableArray array];
    PSSpecifier *g = [PSSpecifier groupSpecifierWithName:XRLL(@"分类")];
    [specs addObject:g];
    for (NSDictionary *c in XRLLoadCategories()) {
        PSSpecifier *row = [PSSpecifier preferenceSpecifierNamed:XRLCategoryDisplayName(c) target:self set:nil get:@selector(xrl_categoryCount:)
                                                          detail:XRLCategoryController.class cell:PSLinkListCell edit:nil];
        NSUInteger n = [counts countForObject:c[@"id"]];
        [row setProperty:c[@"id"] forKey:@"xrlCategoryID"];
        [row setProperty:@(n) forKey:@"xrlCount"];
        [row setProperty:XRLSwatchImage(c[@"color"], 22) forKey:@"iconImage"];
        [specs addObject:row];
    }
    return specs;
}

- (id)xrl_categoryCount:(PSSpecifier *)spec {
    return [NSString stringWithFormat:XRLL(@"%lu 个"), (unsigned long)[[spec propertyForKey:@"xrlCount"] unsignedIntegerValue]];
}

- (void)xrlAddCategory {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:XRLL(@"添加分类") message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = XRLL(@"分类名称"); }];
    [a addAction:[UIAlertAction actionWithTitle:XRLL(@"取消") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:XRLL(@"添加") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *t = [a.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSMutableArray *cats = XRLLoadCategories();
        // 新分类轮流用几种不和系统指示灯撞色的颜色
        NSArray *palette = @[@"#FF375F", @"#5E5CE6", @"#64D2FF", @"#BF5AF2", @"#FF6482", @"#0A84FF"];
        [cats addObject:[@{@"id": NSUUID.UUID.UUIDString, @"name": t.length ? t : XRLL(@"新分类"),
                           @"color": palette[cats.count % palette.count], @"apps": [NSMutableArray array]} mutableCopy]];
        XRLSaveCategories(cats);
        [weakSelf reloadSpecifiers];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return [[self specifierAtIndexPath:indexPath] propertyForKey:@"xrlCategoryID"] != nil;
}

// 分类行左滑删除
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *catID = [[self specifierAtIndexPath:indexPath] propertyForKey:@"xrlCategoryID"];
    if (!catID) return nil;
    __weak typeof(self) weakSelf = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:XRLL(@"删除")
        handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
            NSMutableArray *cats = XRLLoadCategories();
            NSIndexSet *gone = [cats indexesOfObjectsPassingTest:^BOOL(NSDictionary *c, NSUInteger i, BOOL *stop) { return [c[@"id"] isEqualToString:catID]; }];
            [cats removeObjectsAtIndexes:gone];
            XRLSaveCategories(cats);
            done(YES);
            [weakSelf reloadSpecifiers];
        }];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[del]];
    cfg.performsFirstActionWithFullSwipe = NO;
    return cfg;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // 从分类详情页回来：名字 / 颜色 / 数量可能变了
    for (PSSpecifier *spec in _specifiers) {
        if ([spec propertyForKey:@"xrlCategoryID"]) { [self reloadSpecifiers]; break; }
    }
}

- (BOOL)xrl_boolForKey:(NSString *)key {
    for (PSSpecifier *spec in _allSpecifiers) {
        if ([[spec propertyForKey:@"key"] isEqualToString:key]) return [[self readPreferenceValue:spec] boolValue];
    }
    return NO;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    NSString *key = [specifier propertyForKey:@"key"];
    if (!key) return;

    // 模式 / 熄屏呼吸变了：上面那行的说明跟着换
    if ([key isEqualToString:kXRLMode] || [key isEqualToString:kXRLAODBreathe]) {
        for (PSSpecifier *spec in _specifiers) if ([[spec propertyForKey:@"xrlModeLabel"] boolValue]) [self reloadSpecifier:spec animated:NO];
    }

    if ([key isEqualToString:kXRLPrefsLanguage]) {
        gXRLPrefsLanguage = [value integerValue];
        XRLReloadAllPages(self.navigationController);
        return;
    }

    // 「key=值」式的依赖：整页重排（例：颜色来源切换时，分类色 / App 颜色二选一）
    for (PSSpecifier *spec in _allSpecifiers) {
        if ([[spec propertyForKey:@"xrlRequires"] hasPrefix:[key stringByAppendingString:@"="]]) {
            [[XRLPrefs shared] reload];
            [self reloadSpecifiers];
            return;
        }
    }

    // 依赖显示：开关打开时把依赖它的行插回来，关掉时收起
    NSMutableArray *dependents = [NSMutableArray array];
    for (PSSpecifier *spec in _allSpecifiers) {
        if ([[spec propertyForKey:@"xrlRequires"] isEqualToString:key]) [dependents addObject:spec];
    }
    if (!dependents.count) return;
    NSMutableArray *change = [NSMutableArray array];
    for (PSSpecifier *spec in dependents) {
        BOOL shown = [_specifiers containsObject:spec];
        if ([value boolValue] != shown) [change addObject:spec];
    }
    if (!change.count) return;
    if ([value boolValue]) [self insertContiguousSpecifiers:change afterSpecifier:specifier animated:YES];
    else [self removeContiguousSpecifiers:change animated:YES];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [super tableView:tableView cellForRowAtIndexPath:indexPath];
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    // 「推荐」做成小号浅色，只是提示
    if ([[spec propertyForKey:@"xrlModeLabel"] boolValue]) {
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
        cell.detailTextLabel.textColor = UIColor.tertiaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    if ([[spec propertyForKey:@"xrlVersion"] boolValue]) {
        BOOL update = _updateURL != nil;
        cell.detailTextLabel.textColor = update ? UIColor.systemBlueColor : UIColor.secondaryLabelColor;
        cell.accessoryType = update ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
        cell.selectionStyle = update ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    }
    return cell;
}

// 首页状态卡不要卡片底：系统在这之前设好背景，这里最后改成透明（不要在 cell 里改写背景 setter，会无限递归闪退）
- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([PSListController instancesRespondToSelector:_cmd]) [super tableView:tableView willDisplayCell:cell forRowAtIndexPath:indexPath];
    if ([cell isKindOfClass:NSClassFromString(@"XRLStatusCell")]) {
        cell.backgroundColor = UIColor.clearColor;   // 设背景色会重置背景样式，所以先设色、再设透明样式
        cell.backgroundConfiguration = [UIBackgroundConfiguration clearConfiguration];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    PSSpecifier *spec = [self specifierAtIndexPath:indexPath];
    if ([[spec propertyForKey:@"xrlColor"] boolValue]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        NSString *current = XRLSanitizedHexForSpecifier(self, spec);
        __weak typeof(self) weakSelf = self;
        XRLPickColor(self, current, spec.name, ^(NSString *hex) {
            [weakSelf setPreferenceValue:hex specifier:spec];
            [weakSelf reloadSpecifier:spec animated:NO];
        });
        return;
    }
    NSString *bundleID = [spec propertyForKey:@"xrlBundle"];
    if (bundleID) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        [self xrl_editColorForBundle:bundleID specifier:spec cell:[tableView cellForRowAtIndexPath:indexPath]];
        return;
    }
    if ([[spec propertyForKey:@"xrlVersion"] boolValue]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        if (_updateURL) [UIApplication.sharedApplication openURL:_updateURL options:@{} completionHandler:nil];
        return;
    }
    [super tableView:tableView didSelectRowAtIndexPath:indexPath];
}

#pragma mark - App 颜色

- (void)xrl_editColorForBundle:(NSString *)bundleID specifier:(PSSpecifier *)spec cell:(UITableViewCell *)cell {
    BOOL custom = [[XRLPrefs shared] dictionaryForKey:kXRLAppColors][bundleID] != nil;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:spec.name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:XRLL(@"选择颜色") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        XRLPickColor(weakSelf, [[XRLPrefs shared] hexForBundle:bundleID], spec.name, ^(NSString *hex) {
            [weakSelf xrl_setColor:hex forBundle:bundleID specifier:spec];
        });
    }]];
    if (custom) {
        [sheet addAction:[UIAlertAction actionWithTitle:XRLL(@"恢复图标颜色") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf xrl_setColor:nil forBundle:bundleID specifier:spec];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:XRLL(@"取消") style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = cell ?: self.view;
    sheet.popoverPresentationController.sourceRect = (cell ?: self.view).bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)xrl_setColor:(NSString *)hex forBundle:(NSString *)bundleID specifier:(PSSpecifier *)spec {
    NSMutableDictionary *colors = [[[XRLPrefs shared] dictionaryForKey:kXRLAppColors] mutableCopy] ?: [NSMutableDictionary dictionary];
    colors[bundleID] = hex;   // nil = 删除，回到自动识别
    XRLWritePref(kXRLAppColors, colors, YES);
    [[XRLPrefs shared] reload];
    [self reloadSpecifier:spec animated:NO];
}

// 「模式」那行右边：选呼吸时写「推荐」，其他留空
- (id)xrlModeText:(PSSpecifier *)specifier {
    XRLPrefs *p = [XRLPrefs shared];
    [p reload];
    switch ([p integerForKey:kXRLMode fallback:XRLLampModeBreathe]) {
        case XRLLampModeBlink:
        case XRLLampModeSteady: return @"";
        default: return XRLL(@"推荐");
    }
}

// 「熄屏呼吸」那行右边：8 秒写「推荐」，其他留空（具体耗电因机型而异，倍数写在页脚）
- (id)xrlBreatheText:(PSSpecifier *)specifier {
    XRLPrefs *p = [XRLPrefs shared];
    [p reload];
    return [p integerForKey:kXRLAODBreathe fallback:0] == 0 ? XRLL(@"推荐") : @"";
}

#pragma mark - 关于页

- (id)xrlStaticValue:(PSSpecifier *)specifier {
    return [specifier propertyForKey:@"xrlValue"];
}

- (PSSpecifier *)xrl_versionSpecifier {
    for (PSSpecifier *spec in _allSpecifiers ?: [self specifiers]) {
        if ([[spec propertyForKey:@"xrlVersion"] boolValue]) return spec;
    }
    return nil;
}

- (id)xrlVersionValue:(PSSpecifier *)specifier {
    return _newVersion ? [NSString stringWithFormat:XRLL(@"有新版 %@"), _newVersion] : [specifier propertyForKey:@"xrlValue"];
}

// 查最新 Release；没网 / 没发过 / 被限流都当没有更新，不提示
- (void)xrl_checkUpdate {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", kXRLRepo]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    [req setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    __weak typeof(self) weakSelf = self;
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        if (error || !data || ![resp isKindOfClass:[NSHTTPURLResponse class]] || ((NSHTTPURLResponse *)resp).statusCode != 200) return;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:[NSDictionary class]]) return;
        NSString *tag = json[@"tag_name"], *page = json[@"html_url"];
        if (![tag isKindOfClass:[NSString class]] || ![page isKindOfClass:[NSString class]]) return;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf xrl_gotLatest:tag page:[NSURL URLWithString:page]]; });
    }] resume];
}

- (void)xrl_gotLatest:(NSString *)latest page:(NSURL *)page {
    PSSpecifier *spec = [self xrl_versionSpecifier];
    NSString *installed = [spec propertyForKey:@"xrlValue"];
    if (!spec || !page || !installed || !XRLVersionNewer(latest, installed)) return;
    _newVersion = [latest hasPrefix:@"v"] || [latest hasPrefix:@"V"] ? [latest substringFromIndex:1] : latest;
    _updateURL = page;
    [self reloadSpecifier:spec animated:YES];
}

- (void)xrlOpenDiscord {
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:kXRLDiscordURL] options:@{} completionHandler:nil];
}

- (void)xrlOpenIssues {
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"https://github.com/%@/issues/new", kXRLRepo]];
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

// 复制问题信息：版本、系统、机型、改过的设置（数组 / 字典只写数量，不写是哪些 App）。要贴进 GitHub Issue，统一英文
- (void)xrlCopyInfo {
    struct utsname u;
    uname(&u);
    NSMutableString *text = [NSMutableString string];
    [text appendFormat:@"xrlens %@\n", [[self xrl_versionSpecifier] propertyForKey:@"xrlValue"] ?: @"?"];
    [text appendFormat:@"iOS %@ · %s\n", UIDevice.currentDevice.systemVersion, u.machine];
    [text appendString:@"Jailbreak: roothide\n"];
    XRLPrefs *prefs = [XRLPrefs shared];
    [prefs reload];
    CFStringRef domain = (__bridge CFStringRef)XRL_PREFS_DOMAIN;
    NSArray *keys = CFBridgingRelease(CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost));
    if (!keys.count) {
        [text appendString:@"Settings: all default\n"];
    } else {
        [text appendString:@"Changed settings:\n"];
        for (NSString *key in [keys sortedArrayUsingSelector:@selector(compare:)]) {
            id v = [prefs objectForKey:key];
            if ([v isKindOfClass:[NSArray class]] || [v isKindOfClass:[NSDictionary class]])
                [text appendFormat:@"  %@ = %lu items\n", key, (unsigned long)[v count]];
            else
                [text appendFormat:@"  %@ = %@\n", key, v];
        }
    }
    UIPasteboard.generalPasteboard.string = text;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:XRLL(@"已复制") message:text preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:XRLL(@"好") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// 重置：删掉偏好域里的设置键，seenApps 是 SpringBoard 记下的数据，保留
- (void)xrlResetAll {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:XRLL(@"重置所有设置")
        message:XRLL(@"xrlens 的所有设置都会恢复默认。确定吗？") preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:XRLL(@"取消") style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:XRLL(@"重置") style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
        CFStringRef domain = (__bridge CFStringRef)XRL_PREFS_DOMAIN;
        NSMutableArray *keys = [CFBridgingRelease(CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)) mutableCopy];
        [keys removeObject:kXRLSeenApps];
        if (keys.count) CFPreferencesSetMultiple(NULL, (__bridge CFArrayRef)keys, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR(XRL_PREFS_CHANGED), NULL, NULL, YES);
        gXRLPrefsLanguage = -1;
        XRLReloadAllPages(weakSelf.navigationController);
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

@implementation XRLRootListController

- (NSString *)xrl_plistName {
    return @"Root";
}

@end
