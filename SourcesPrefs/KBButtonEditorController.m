#import "KBButtonEditorController.h"
#import "KBDock.h"
#import "KBButtons.h"

static void ES(NSString *k, id v) {
    CFPreferencesSetValue((__bridge CFStringRef)k, (__bridge CFPropertyListRef)v,
                          (__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                          kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)KBReloadNote, NULL, NULL, true);
}

static NSDictionary *KBStyles(void) {
    id v = (__bridge_transfer id)CFPreferencesCopyValue(CFSTR("styles"),
                                                        (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
    return [v isKindOfClass:[NSDictionary class]] ? v : @{};
}

@interface KBButtonEditorController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) UIButton *preview;
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *rows;
@property (nonatomic, strong) NSMutableArray<KBButton *> *buttons;
@property (nonatomic, assign) NSInteger index;
@end

@implementation KBButtonEditorController

- (instancetype)initWithIndex:(NSInteger)index {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _index = index;
        self.title = @"编辑按钮";
    }
    return self;
}

- (KBButton *)button {
    if (self.index < 0 || self.index >= (NSInteger)self.buttons.count) return nil;
    return self.buttons[(NSUInteger)self.index];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.buttons = [KBButtons() mutableCopy];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"生效" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(apply)];

    UIView *wrap = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 110)];
    wrap.backgroundColor = [UIColor systemGray4Color];
    _preview = [UIButton buttonWithType:UIButtonTypeCustom];
    [wrap addSubview:_preview];
    _table = [[UITableView alloc] initWithFrame:CGRectMake(0, 110, self.view.bounds.size.width,
                                                            self.view.bounds.size.height - 110)
                                           style:UITableViewStyleInsetGrouped];
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:wrap];
    [self.view addSubview:_table];

    [self buildRows];
    [self refreshPreview];
}

- (void)buildRows {
    KBButton *b = [self button];
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:@{@"k": @"type", @"t": @"按钮类型"}];
    [rows addObject:[b.type isEqualToString:@"group"]
                         ? @{@"k": @"group", @"t": @"选择分组"}
                         : @{@"k": @"action", @"t": @"选择快捷键"}];
    [rows addObject:@{@"k": @"title", @"t": @"标题"}];
    [rows addObject:@{@"k": @"iconType", @"t": @"图标类型"}];
    if (![b.iconType isEqualToString:@"none"]) {
        [rows addObject:@{@"k": @"iconName", @"t": @"图标名字"}];
    }
    [rows addObject:@{@"k": @"style", @"t": @"选择按钮样式"}];
    [rows addObject:@{@"k": @"saveStyle", @"t": @"保存样式"}];
    [rows addObject:@{@"k": @"delStyle", @"t": @"删除样式"}];
    [rows addObject:@{@"k": @"slider:w", @"t": @"宽度", @"min": @24, @"max": @120, @"def": @44}];
    [rows addObject:@{@"k": @"slider:h", @"t": @"高度", @"min": @18, @"max": @60, @"def": @32}];
    [rows addObject:@{@"k": @"slider:radius", @"t": @"圆角半径", @"min": @0, @"max": @20, @"def": @5}];
    [rows addObject:@{@"k": @"slider:iconSize", @"t": @"图标大小", @"min": @8, @"max": @30, @"def": @18}];
    [rows addObject:@{@"k": @"iconColor", @"t": @"图标颜色"}];
    [rows addObject:@{@"k": @"slider:alpha", @"t": @"背景颜色透明度", @"min": @0, @"max": @100, @"def": @100}];
    [rows addObject:@{@"k": @"color:bg", @"t": @"背景颜色"}];
    [rows addObject:@{@"k": @"color:bd", @"t": @"边框颜色"}];
    [rows addObject:@{@"k": @"color:fg", @"t": @"标题颜色"}];
    [rows addObject:@{@"k": @"bold", @"t": @"标题使用粗体"}];
    [rows addObject:@{@"k": @"slider:font", @"t": @"标题字体大小", @"min": @8, @"max": @20, @"def": @11}];
    self.rows = rows;
    [_table reloadData];
}

- (id)styleValue:(NSString *)key def:(id)def {
    id v = [self button].style[key];
    return v ?: def;
}

- (void)setStyleValue:(NSString *)key value:(id)value {
    KBButton *b = [self button];
    if (b == nil) return;
    NSMutableDictionary *d = [b.style mutableCopy] ?: [NSMutableDictionary dictionary];
    if (value == nil) [d removeObjectForKey:key];
    else d[key] = value;
    b.style = d;
    [self save];
}

- (void)save {
    KBSetButtons(self.buttons);
    [self refreshPreview];
}

- (void)apply {
    [self save];
    [self.navigationController popViewControllerAnimated:YES];
}

#pragma mark - table

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return (NSInteger)self.rows.count;
}

- (NSString *)detailFor:(NSString *)k {
    KBButton *b = [self button];
    if ([k isEqualToString:@"type"]) return [b.type isEqualToString:@"group"] ? @"文本分组" : @"快捷操作";
    if ([k isEqualToString:@"action"]) return KBActionTitle([b resolvedAction] ?: @"none");
    if ([k isEqualToString:@"group"]) return KBPhraseGroupName((int)b.group) ?: [NSString stringWithFormat:@"第 %ld 组", (long)b.group];
    if ([k isEqualToString:@"iconType"]) return [b.iconType isEqualToString:@"none"] ? @"不使用" : @"符号图标";
    if ([k isEqualToString:@"iconName"]) return b.icon.length ? b.icon : @"flag";
    if ([k isEqualToString:@"iconColor"]) return @"黑白自适应";
    if ([k hasPrefix:@"color:"]) {
        NSString *v = [self styleValue:[k substringFromIndex:6] def:@""];
        return [v isKindOfClass:[NSString class]] && v.length ? v : @"颜色 1/颜色 2";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.rows[(NSUInteger)ip.row];
    NSString *k = row[@"k"];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                                   reuseIdentifier:nil];
    cell.textLabel.text = row[@"t"];
    cell.textLabel.font = [UIFont systemFontOfSize:16];

    if ([k isEqualToString:@"style"]) {
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
        cell.textLabel.font = [UIFont systemFontOfSize:16];
    } else if ([k isEqualToString:@"title"] || [k isEqualToString:@"iconName"]) {
        UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(cell.contentView.bounds.size.width * 0.3,
                                                                       0, cell.contentView.bounds.size.width * 0.68, 44)];
        tf.text = [k isEqualToString:@"title"] ? [self button].title : [self button].icon;
        tf.placeholder = [k isEqualToString:@"title"] ? @"若不需要标题请留空" : @"SF Symbol 名";
        tf.textAlignment = NSTextAlignmentLeft;
        tf.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        tf.tag = 900 + ip.row;
        [tf addTarget:self action:@selector(textChanged:) forControlEvents:UIControlEventEditingChanged];
        [cell.contentView addSubview:tf];
        if ([k isEqualToString:@"iconName"]) {
            UIButton *get = [UIButton buttonWithType:UIButtonTypeSystem];
            get.frame = CGRectMake(cell.contentView.bounds.size.width - 64, 6, 58, 32);
            [get setTitle:@"获取" forState:UIControlStateNormal];
            get.backgroundColor = [UIColor tertiarySystemFillColor];
            get.layer.cornerRadius = 8;
            get.titleLabel.font = [UIFont systemFontOfSize:14];
            get.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
            [get addTarget:self action:@selector(fetchIcon) forControlEvents:UIControlEventTouchUpInside];
            [cell.contentView addSubview:get];
            tf.frame = CGRectMake(84, 0, cell.contentView.bounds.size.width - 160, 44);
        }
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([k isEqualToString:@"bold"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = [[self styleValue:@"bold" def:@0] boolValue];
        sw.tag = 900 + ip.row;
        [sw addTarget:self action:@selector(switchChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([k hasPrefix:@"slider:"]) {
        NSString *f = [k substringFromIndex:7];
        CGFloat min = [row[@"min"] doubleValue], max = [row[@"max"] doubleValue];
        UISlider *sl = [[UISlider alloc] initWithFrame:CGRectMake(86, 0, cell.contentView.bounds.size.width - 150, 44)];
        sl.minimumValue = (float)min;
        sl.maximumValue = (float)max;
        sl.value = [[self styleValue:f def:row[@"def"]] floatValue];
        sl.tag = 900 + ip.row;
        [sl addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        [cell.contentView addSubview:sl];

        UILabel *value = [[UILabel alloc] initWithFrame:CGRectMake(cell.contentView.bounds.size.width * 0.42,
                                                                  -4, 80, 16)];
        value.text = [NSString stringWithFormat:@"%.1f", sl.value];
        value.font = [UIFont systemFontOfSize:12];
        value.textAlignment = NSTextAlignmentCenter;
        value.tag = 800 + ip.row;
        [cell.contentView addSubview:value];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([k isEqualToString:@"saveStyle"] || [k isEqualToString:@"delStyle"]) {
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    } else {
        cell.detailTextLabel.text = [self detailFor:k];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tv deselectRowAtIndexPath:ip animated:YES];
    NSString *k = self.rows[(NSUInteger)ip.row][@"k"];
    if ([k isEqualToString:@"type"]) {
        [self choose:@"按钮类型" options:@[@"action", @"group"] titles:@[@"快捷操作", @"文本分组"]
              current:[self button].type handler:^(id v) {
            self.buttons[(NSUInteger)self.index].type = v;
            [self save];
            [self buildRows];
        }];
    } else if ([k isEqualToString:@"action"]) {
        NSMutableArray *opts = [@[@"none"] mutableCopy];
        [opts addObjectsFromArray:KBActionIdentifiers()];
        NSMutableArray *titles = [@[@"不使用"] mutableCopy];
        [titles addObjectsFromArray:KBActionTitles()];
        [self choose:@"选择快捷键" options:opts titles:titles
              current:[self button].action handler:^(id v) {
            self.buttons[(NSUInteger)self.index].action = [v isEqualToString:@"none"] ? @"" : v;
            [self save];
            [self buildRows];
        }];
    } else if ([k isEqualToString:@"group"]) {
        NSMutableArray *opts = [NSMutableArray array];
        NSMutableArray *titles = [NSMutableArray array];
        for (int g = 1; g <= 10; g++) {
            [opts addObject:@(g)];
            [titles addObject:KBPhraseGroupName(g) ?: [NSString stringWithFormat:@"第 %d 组", g]];
        }
        [self choose:@"选择分组" options:opts titles:titles current:@([self button].group)
             handler:^(id v) {
            self.buttons[(NSUInteger)self.index].group = [v integerValue];
            [self save];
            [self buildRows];
        }];
    } else if ([k isEqualToString:@"iconType"]) {
        [self choose:@"图标类型" options:@[@"sym", @"none"] titles:@[@"符号图标", @"不使用"]
              current:[self button].iconType handler:^(id v) {
            self.buttons[(NSUInteger)self.index].iconType = v;
            [self save];
            [self buildRows];
        }];
    } else if ([k isEqualToString:@"iconColor"]) {
        [self choose:@"图标颜色" options:@[@"auto"] titles:@[@"黑白自适应"] current:@"auto"
             handler:^(id v) { }];
    } else if ([k hasPrefix:@"color:"]) {
        [self chooseColor:[k substringFromIndex:6]];
    } else if ([k isEqualToString:@"saveStyle"]) {
        [self saveStyle];
    } else if ([k isEqualToString:@"delStyle"]) {
        [self deleteStyle];
    } else if ([k isEqualToString:@"style"]) {
        [self chooseStyle];
    }
}

- (void)choose:(NSString *)title options:(NSArray *)opts titles:(NSArray *)titles
       current:(id)cur handler:(void (^)(id))handler {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    for (NSUInteger i = 0; i < opts.count; i++) {
        id o = opts[i];
        BOOL on = [[o description] isEqualToString:[cur description]];
        NSString *t = on ? [NSString stringWithFormat:@"✓ %@", titles[i]] : titles[i];
        [ac addAction:[UIAlertAction actionWithTitle:t style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) { handler(o); }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

static NSArray<NSString *> *KBPalette(void) {
    return @[@"#FFFFFF", @"#000000", @"#FFCC00", @"#F6941D", @"#34C759", @"#007AFF",
             @"#FF3B30", @"#8E8E93", @"#1C1C1E", @"#F2F2F7"];
}

- (void)chooseColor:(NSString *)field {
    NSString *cur = [self styleValue:field def:@""];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"颜色"
                                                               message:@"格式：#RRGGBB，可填 “暗黑|其它” 两套"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = [cur isKindOfClass:[NSString class]] ? cur : @"";
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        [self setStyleValue:field value:(ac.textFields.firstObject.text ?: @"")];
        [self.table reloadData];
    }]];
    for (NSString *hex in KBPalette()) {
        [ac addAction:[UIAlertAction actionWithTitle:hex style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) {
            [self setStyleValue:field value:hex];
            [self.table reloadData];
        }]];
    }
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)chooseStyle {
    NSDictionary *all = KBStyles();
    if (all.count == 0) {
        [self choose:@"还没有保存的样式" options:@[@"ok"] titles:@[@"好"] current:nil handler:^(id v) {}];
        return;
    }
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [self choose:@"选择按钮样式" options:names titles:names current:nil handler:^(id name) {
        NSDictionary *snap = all[name];
        KBButton *b = self.buttons[(NSUInteger)self.index];
        b.style = snap;
        [self save];
        [self buildRows];
    }];
}

- (void)saveStyle {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存样式" message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"样式名称"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        NSString *name = [ac.textFields.firstObject.text ?: @""
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (name.length == 0) return;
        NSMutableDictionary *all = [KBStyles() mutableCopy];
        all[name] = [self button].style ?: @{};
        ES(@"styles", all);
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)deleteStyle {
    NSDictionary *all = KBStyles();
    if (all.count == 0) return;
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"删除样式" message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    for (NSString *n in names) {
        [ac addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *a) {
            NSMutableDictionary *m = [all mutableCopy];
            [m removeObjectForKey:n];
            ES(@"styles", m);
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)fetchIcon {
    [self choose:@"常用图标" options:@[@"flag", @"doc.on.doc", @"scissors", @"doc.on.clipboard",
                                      @"text.cursor", @"arrow.left.circle", @"arrow.right.circle",
                                      @"arrow.uturn.backward", @"arrow.uturn.forward", @"mic",
                                      @"globe", @"keyboard.chevron.compact.down",
                                      @"clock.arrow.circlepath", @"circle.grid.3x3.fill"]
          titles:@[@"标记", @"复制", @"剪切", @"粘贴", @"光标", @"左移", @"右移", @"撤销",
                   @"重做", @"听写", @"地球", @"收起键盘", @"历史", @"九宫格"]
         current:[self button].icon handler:^(id v) {
        self.buttons[(NSUInteger)self.index].icon = v;
        [self save];
        [self.table reloadData];
    }];
}

#pragma mark - input

- (void)textChanged:(UITextField *)tf {
    NSInteger row = tf.tag - 900;
    if (row < 0 || row >= (NSInteger)self.rows.count) return;
    NSString *k = self.rows[(NSUInteger)row][@"k"];
    if ([k isEqualToString:@"title"]) self.buttons[(NSUInteger)self.index].title = tf.text ?: @"";
    if ([k isEqualToString:@"iconName"]) self.buttons[(NSUInteger)self.index].icon = tf.text ?: @"";
    [self save];
}

- (void)switchChanged:(UISwitch *)sw {
    [self setStyleValue:@"bold" value:@(sw.isOn)];
}

- (void)sliderChanged:(UISlider *)sl {
    NSInteger row = sl.tag - 900;
    if (row < 0 || row >= (NSInteger)self.rows.count) return;
    NSString *k = self.rows[(NSUInteger)row][@"k"];
    NSString *f = [k substringFromIndex:7];
    [self setStyleValue:f value:@(round(sl.value * 10) / 10.0)];
    UILabel *l = [self.table viewWithTag:800 + row];
    l.text = [NSString stringWithFormat:@"%.1f", sl.value];
}

- (void)refreshPreview {
    KBButton *b = [self button];
    if (b == nil) return;
    KBStyle base = KBSettingsLoad();
    KBStyle st = KBButtonStyle(b, base, self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    NSString *title = b.title.length ? b.title : KBActionTitle([b resolvedAction] ?: @"none");
    [_preview setTitle:title forState:UIControlStateNormal];
    _preview.frame = CGRectMake((self.view.bounds.size.width - st.btnW) / 2.0, 30, st.btnW, st.btnH);
    _preview.backgroundColor = st.bgColor ?: [UIColor whiteColor];
    _preview.titleLabel.font = st.bold ? [UIFont boldSystemFontOfSize:st.fontSize]
                                      : [UIFont systemFontOfSize:st.fontSize];
    [_preview setTitleColor:st.textColor ?: [UIColor darkTextColor] forState:UIControlStateNormal];
    _preview.layer.cornerRadius = st.radius;
    _preview.layer.borderWidth = 0.5;
    _preview.layer.borderColor = (st.borderColor ?: [UIColor grayColor]).CGColor;
    _preview.clipsToBounds = YES;
    if ([b.iconType isEqualToString:@"sym"] && b.icon.length) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:st.iconSize
                                                            weight:st.bold ? UIImageSymbolWeightSemibold
                                                                          : UIImageSymbolWeightRegular];
        [_preview setImage:[[UIImage systemImageNamed:b.icon] imageByApplyingSymbolConfiguration:cfg]
                  forState:UIControlStateNormal];
        _preview.tintColor = st.textColor ?: [UIColor darkTextColor];
    } else {
        [_preview setImage:nil forState:UIControlStateNormal];
    }
}

@end
