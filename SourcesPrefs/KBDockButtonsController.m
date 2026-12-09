#import "KBDockButtonsController.h"
#import "KBButtonEditorController.h"
#import "KBDock.h"
#import "KBButtons.h"

static id TG(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void TS(NSString *key, id value) {
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                          (__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                          kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)KBReloadNote, NULL, NULL, true);
}

@interface KBDockButtonsController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSMutableArray<KBButton *> *buttons;
@end

@implementation KBDockButtonsController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"键盘 Dock 栏快捷键";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                      target:self action:@selector(addButton)],
        [[UIBarButtonItem alloc] initWithTitle:@"编辑" style:UIBarButtonItemStylePlain
                                        target:self action:@selector(toggleEdit)],
    ];
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = 56;
    [self.view addSubview:_table];
    [self reload];
}

- (void)reload {
    self.buttons = [KBButtons() mutableCopy];
    [_table reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)toggleEdit {
    [_table setEditing:!_table.isEditing animated:YES];
    self.navigationItem.rightBarButtonItems.lastObject.title = _table.isEditing ? @"完成" : @"编辑";
}

- (void)addButton {
    KBButton *b = [[KBButton alloc] init];
    b.type = @"action";
    b.action = @"";
    b.title = @"";
    b.iconType = @"none";
    b.icon = @"";
    b.group = 1;
    b.style = @{};
    [self.buttons addObject:b];
    KBSetButtons(self.buttons);
    [self reload];
    KBButtonEditorController *vc = [[KBButtonEditorController alloc] initWithIndex:(NSInteger)self.buttons.count - 1];
    [self.navigationController pushViewController:vc animated:YES];
}

#pragma mark - themes

- (NSDictionary *)themes {
    id v = TG(@"themes");
    return [v isKindOfClass:[NSDictionary class]] ? v : @{};
}

- (void)saveTheme {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存主题" message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"主题名称"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        NSString *name = [ac.textFields.firstObject.text ?: @""
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (name.length == 0) return;
        NSMutableDictionary *all = [[self themes] mutableCopy];
        all[name] = @{@"buttons": KBButtons().count ? [self dictionaries] : @[]};
        TS(@"themes", all);
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (NSArray *)dictionaries {
    NSMutableArray *arr = [NSMutableArray array];
    for (KBButton *b in KBButtons()) [arr addObject:[b dictionary]];
    return arr;
}

- (void)pickTheme {
    NSDictionary *all = [self themes];
    if (all.count == 0) return;
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"选择主题" message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    for (NSString *n in names) {
        [ac addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
            NSArray *list = all[n][@"buttons"];
            if (![list isKindOfClass:[NSArray class]]) return;
            TS(@"buttons", list);
            [self reload];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)deleteTheme {
    NSDictionary *all = [self themes];
    if (all.count == 0) return;
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"删除主题" message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    for (NSString *n in names) {
        [ac addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *a) {
            NSMutableDictionary *m = [all mutableCopy];
            [m removeObjectForKey:n];
            TS(@"themes", m);
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)videoTutorial {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"视频教程"
                                                                message:@"这一版没有附带视频，用法：点列表里的按钮进入二级页，选功能、改样式后点右上角「生效」。"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.buttons.count + 2;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    NSInteger row = ip.row;
    if (row == 0) {
        cell.textLabel.text = @"保存主题       选择主题       删除主题";
        cell.textLabel.font = [UIFont systemFontOfSize:15];
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (row == 1) {
        cell.textLabel.text = @"视频教程";
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    KBButton *b = self.buttons[(NSUInteger)(row - 2)];
    NSString *title = b.title.length ? b.title : KBActionTitle([b resolvedAction] ?: @"none");
    cell.textLabel.text = title.length ? title : @"未设置";
    cell.textLabel.font = [UIFont systemFontOfSize:16];
    if ([b.iconType isEqualToString:@"sym"] && b.icon.length) {
        cell.imageView.image = [UIImage systemImageNamed:b.icon];
        cell.imageView.tintColor = [UIColor labelColor];
    }
    if ([b.type isEqualToString:@"group"]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu 条",
                                     (unsigned long)KBPhraseGroup((int)b.group).count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.detailTextLabel.text = KBActionTitle([b resolvedAction] ?: @"none");
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    if (ip.row == 0) {
        UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"主题" message:nil
                                                               preferredStyle:UIAlertControllerStyleActionSheet];
        [ac addAction:[UIAlertAction actionWithTitle:@"保存主题" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self saveTheme]; }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"选择主题" style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) { [self pickTheme]; }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"删除主题" style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *a) { [self deleteTheme]; }]];
        [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:ac animated:YES completion:nil];
        return;
    }
    if (ip.row == 1) {
        [self videoTutorial];
        return;
    }
    KBButtonEditorController *vc = [[KBButtonEditorController alloc] initWithIndex:ip.row - 2];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)tableView:(UITableView *)tv commitEditingStyle:(UITableViewCellEditingStyle)style
 forRowAtIndexPath:(NSIndexPath *)ip {
    if (style != UITableViewCellEditingStyleDelete || ip.row < 2) return;
    [self.buttons removeObjectAtIndex:(NSUInteger)(ip.row - 2)];
    KBSetButtons(self.buttons);
    [tv reloadData];
}

- (BOOL)tableView:(UITableView *)tv canEditRowAtIndexPath:(NSIndexPath *)ip {
    return ip.row >= 2;
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tv editingStyleForRowAtIndexPath:(NSIndexPath *)ip {
    return ip.row >= 2 ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

@end
