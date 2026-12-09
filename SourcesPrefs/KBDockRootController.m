#import "KBDockRootController.h"
#import "KBDockButtonsController.h"
#import "KBDock.h"
#import "KBButtons.h"
#import <Preferences/PSListController.h>
#import <objc/message.h>

static id RG(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void RS(NSString *key, id value) {
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                          (__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                          kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)KBReloadNote, NULL, NULL, true);
}

typedef NS_ENUM(NSInteger, KBRowKind) {
    KBRowGroup = 0,
    KBRowSwitch,
    KBRowLink,
    KBRowSlider,
    KBRowText,
    KBRowButton,
};

@interface KBDockRootController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *rows;
@end

@implementation KBDockRootController

- (void)loadView {
    UIView *root = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 400, 800)];
    root.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.view = root;
    _table = [[UITableView alloc] initWithFrame:root.bounds style:UITableViewStyleInsetGrouped];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.dataSource = self;
    _table.delegate = self;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [root addSubview:_table];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"键盘 Dock 栏";
    [self buildRows];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self buildRows];
}

- (void)buildRows {
    NSMutableArray *r = [NSMutableArray array];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"开启常用语功能", @"key": @"phrasesEnabled", @"def": @YES}];
    [r addObject:@{@"kind": @(KBRowText), @"title": @"测试文本框"}];
    [r addObject:@{@"kind": @(KBRowLink), @"title": @"键盘 Dock 栏快捷键",
                   @"detail": [NSString stringWithFormat:@"%lu组", (unsigned long)KBButtons().count],
                   @"sel": @"openDockButtons",
                   @"footer": @"在测试文本框里点一下，就能看到按钮栏的实际效果。"}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"选择文本后退出选择界面", @"key": @"dismissSelection", @"def": @NO}];
    [r addObject:@{@"kind": @(KBRowGroup), @"title": @""}];
    [r addObject:@{@"kind": @(KBRowSlider), @"title": @"分组列表上下位移", @"key": @"offsetY",
                   @"min": @-100, @"max": @100, @"def": @0, @"step": @1}];
    [r addObject:@{@"kind": @(KBRowSlider), @"title": @"分组列表左右位移", @"key": @"offsetX",
                   @"min": @-100, @"max": @100, @"def": @0, @"step": @1}];
    [r addObject:@{@"kind": @(KBRowSlider), @"title": @"历史记录条数", @"key": @"historyLimit",
                   @"min": @20, @"max": @500, @"def": @150, @"step": @10}];
    [r addObject:@{@"kind": @(KBRowSlider), @"title": @"显示列数", @"key": @"rows",
                   @"min": @1, @"max": @3, @"def": @2, @"step": @1}];
    [r addObject:@{@"kind": @(KBRowGroup), @"title": @""}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"隐藏地球和听写图标", @"key": @"hideGlobeMic",
                   @"def": @YES,
                   @"footer": @"仅隐藏键盘底部那一行的系统按钮；第三方输入法自带的地球键不受影响。"}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"隐藏听写键盘图标", @"key": @"hideDictation",
                   @"def": @YES, @"footer": @"关闭后保留听写（麦克风）按钮。"}];
    [r addObject:@{@"kind": @(KBRowGroup), @"title": @""}];
    [r addObject:@{@"kind": @(KBRowLink), @"title": @"菜单栏快捷键", @"detail": @"16条",
                   @"sel": @"menuShortcuts"}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"监听剪贴板", @"key": @"monitorClipboard", @"def": @YES}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"剪贴板接力", @"key": @"handoff", @"def": @NO,
                   @"footer": @"把 Mac 上复制的文本也记进历史，依赖系统通用剪贴板，暂未接上。"}];
    [r addObject:@{@"kind": @(KBRowLink), @"title": @"排除应用",
                   @"detail": [NSString stringWithFormat:@"%lu个", (unsigned long)KBExcludedApps().count],
                   @"sel": @"excludedApps",
                   @"footer": @"填入 Bundle ID，用逗号分隔；这些 App 里不显示按钮栏。"}];
    [r addObject:@{@"kind": @(KBRowGroup), @"title": @""}];
    [r addObject:@{@"kind": @(KBRowSwitch), @"title": @"开启键盘 Dock 栏", @"key": @"enabled", @"def": @YES}];
    [r addObject:@{@"kind": @(KBRowButton), @"title": @"恢复本页默认设置", @"sel": @"resetPage"}];
    self.rows = r;
    [_table reloadData];
}

#pragma mark - values

- (id)valueForRow:(NSDictionary *)row {
    id v = RG(row[@"key"]);
    return v ?: row[@"def"];
}

- (void)store:(id)value forRow:(NSDictionary *)row {
    RS(row[@"key"], value);
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)self.rows.count;
}

- (CGFloat)tableView:(UITableView *)tv heightForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.rows[(NSUInteger)ip.row];
    if ([row[@"kind"] integerValue] == KBRowGroup) return row[@"footer"] ? 30 : 12;
    if ([row[@"kind"] integerValue] == KBRowSlider) return 66;
    return 44;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.rows[(NSUInteger)ip.row];
    KBRowKind kind = (KBRowKind)[row[@"kind"] integerValue];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    cell.textLabel.text = row[@"title"];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;

    switch (kind) {
        case KBRowGroup:
            cell.backgroundColor = [UIColor clearColor];
            cell.textLabel.text = row[@"footer"] ?: @"";
            cell.textLabel.font = [UIFont systemFontOfSize:12];
            cell.textLabel.textColor = [UIColor secondaryLabelColor];
            cell.textLabel.numberOfLines = 0;
            break;
        case KBRowSwitch: {
            UISwitch *sw = [[UISwitch alloc] init];
            sw.on = [[self valueForRow:row] boolValue];
            sw.tag = 900 + ip.row;
            [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = sw;
            break;
        }
        case KBRowLink:
            cell.detailTextLabel.text = row[@"detail"];
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            break;
        case KBRowText: {
            UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(130, 0,
                                                                           cell.contentView.bounds.size.width - 150, 44)];
            tf.placeholder = @"在这里试一下";
            tf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [cell.contentView addSubview:tf];
            break;
        }
        case KBRowSlider: {
            double val = [[self valueForRow:row] doubleValue];
            UILabel *value = [[UILabel alloc] initWithFrame:CGRectMake(60, 2, cell.contentView.bounds.size.width - 120, 18)];
            value.text = [NSString stringWithFormat:@"%.1f", val];
            value.font = [UIFont systemFontOfSize:12];
            value.textAlignment = NSTextAlignmentCenter;
            value.tag = 800 + ip.row;
            [cell.contentView addSubview:value];

            UIButton *minus = [UIButton buttonWithType:UIButtonTypeSystem];
            minus.frame = CGRectMake(96, 26, 32, 30);
            [minus setTitle:@"-" forState:UIControlStateNormal];
            minus.backgroundColor = [UIColor tertiarySystemFillColor];
            minus.layer.cornerRadius = 6;
            minus.tag = 600 + ip.row;
            [minus addTarget:self action:@selector(stepDown:) forControlEvents:UIControlEventTouchUpInside];
            [cell.contentView addSubview:minus];

            UIButton *plus = [UIButton buttonWithType:UIButtonTypeSystem];
            plus.frame = CGRectMake(cell.contentView.bounds.size.width - 46, 26, 32, 30);
            plus.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
            [plus setTitle:@"+" forState:UIControlStateNormal];
            plus.backgroundColor = [UIColor tertiarySystemFillColor];
            plus.layer.cornerRadius = 6;
            plus.tag = 500 + ip.row;
            [plus addTarget:self action:@selector(stepUp:) forControlEvents:UIControlEventTouchUpInside];
            [cell.contentView addSubview:plus];

            UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(132, 26,
                                                                     cell.contentView.bounds.size.width - 190, 30)];
            sl.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            sl.minimumValue = [row[@"min"] floatValue];
            sl.maximumValue = [row[@"max"] floatValue];
            sl.value = (float)val;
            sl.tag = 900 + ip.row;
            [sl addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
            [cell.contentView addSubview:sl];
            break;
        }
        case KBRowButton:
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.textLabel.textAlignment = NSTextAlignmentCenter;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            break;
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSDictionary *row = self.rows[(NSUInteger)ip.row];
    KBRowKind kind = (KBRowKind)[row[@"kind"] integerValue];
    if (kind == KBRowLink) {
        NSString *sel = row[@"sel"];
        if ([sel isEqualToString:@"openDockButtons"]) {
            [self push:[[KBDockButtonsController alloc] init]];
        } else if ([sel isEqualToString:@"menuShortcuts"]) {
            [self alert:@"菜单栏快捷键" message:@"选区菜单的 16 条系统快捷键这一版没有改，用系统自带即可。"];
        } else if ([sel isEqualToString:@"excludedApps"]) {
            [self editExcluded];
        }
    } else if (kind == KBRowButton && [row[@"sel"] isEqualToString:@"resetPage"]) {
        [self resetPage];
    }
}

#pragma mark - controls

- (void)switchChanged:(UISwitch *)sw {
    NSInteger rowIndex = sw.tag - 900;
    if (rowIndex < 0 || rowIndex >= (NSInteger)self.rows.count) return;
    [self store:@(sw.isOn) forRow:self.rows[(NSUInteger)rowIndex]];
}

- (void)sliderChanged:(UISlider *)sl {
    NSInteger rowIndex = sl.tag - 900;
    if (rowIndex < 0 || rowIndex >= (NSInteger)self.rows.count) return;
    NSDictionary *row = self.rows[(NSUInteger)rowIndex];
    double step = [row[@"step"] doubleValue];
    double v = step > 1 ? round(sl.value / step) * step : round(sl.value * 10) / 10.0;
    UILabel *label = [self.table viewWithTag:800 + rowIndex];
    label.text = [NSString stringWithFormat:@"%.1f", v];
    [self store:@(v) forRow:row];
}

- (void)stepUp:(UIButton *)sender { [self step:sender delta:1]; }
- (void)stepDown:(UIButton *)sender { [self step:sender delta:-1]; }

- (void)step:(UIButton *)sender delta:(double)dir {
    NSInteger rowIndex = sender.tag >= 600 ? sender.tag - 600 : sender.tag - 500;
    if (rowIndex < 0 || rowIndex >= (NSInteger)self.rows.count) return;
    NSDictionary *row = self.rows[(NSUInteger)rowIndex];
    double step = [row[@"step"] doubleValue];
    double cur = [[self valueForRow:row] doubleValue];
    double v = cur + dir * step;
    v = MIN(MAX(v, [row[@"min"] doubleValue]), [row[@"max"] doubleValue]);
    [self store:@(v) forRow:row];
    UILabel *label = [self.table viewWithTag:800 + rowIndex];
    label.text = [NSString stringWithFormat:@"%.1f", v];
    UISlider *sl = [self.table viewWithTag:900 + rowIndex];
    if ([sl isKindOfClass:[UISlider class]]) sl.value = (float)v;
}

#pragma mark - actions

- (void)push:(UIViewController *)vc {
    if (self.navigationController != nil) {
        [self.navigationController pushViewController:vc animated:YES];
    } else {
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
        [self presentViewController:nav animated:YES completion:nil];
    }
}

- (void)alert:(NSString *)title message:(NSString *)message {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:message
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)editExcluded {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"排除应用"
                                                                message:@"Bundle ID，逗号分隔"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [KBExcludedApps() componentsJoinedByString:@","];
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        RS(@"excludeApps", ac.textFields.firstObject.text ?: @"");
        [self buildRows];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)resetPage {
    for (NSString *key in @[@"phrasesEnabled", @"dismissSelection", @"offsetX", @"offsetY",
                            @"historyLimit", @"rows", @"hideGlobeMic", @"hideDictation",
                            @"monitorClipboard", @"handoff", @"excludeApps", @"buttons"]) {
        CFPreferencesSetValue((__bridge CFStringRef)key, NULL, (__bridge CFStringRef)KBDomain,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    }
    CFPreferencesSynchronize((__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)KBReloadNote, NULL, NULL, true);
    [self buildRows];
}

@end
