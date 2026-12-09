#import "KBDock.h"
#import <Preferences/PSListController.h>
#import "KBPromptEditor.h"
#import <objc/runtime.h>
#import <os/log.h>
#import <notify.h>

static NSString *const kPost = @"com.apelin.keyboarddock/reload";

static id KBGet(NSString *key) {
    CFStringRef k = (__bridge CFStringRef)key;
    return (__bridge_transfer id)CFPreferencesCopyValue(k, (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void KBSet(NSString *key, id value) {
    CFStringRef k = (__bridge CFStringRef)key;
    CFStringRef d = (__bridge CFStringRef)KBDomain;
    if (value == nil) {
        CFPreferencesSetValue(k, NULL, d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    } else {
        CFPreferencesSetValue(k, (__bridge CFPropertyListRef)value, d, kCFPreferencesCurrentUser,
                              kCFPreferencesAnyHost);
    }
    CFPreferencesSynchronize(d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    notify_post(kPost.UTF8String);
}

static NSDictionary *KBStyleDefaults(void);

@interface KBDockRootListController : PSListController
@end

@implementation KBDockRootListController

#pragma mark - rows

- (PSSpecifier *)kbSwitch:(NSString *)title key:(NSString *)key def:(BOOL)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:title target:self
                                                        set:@selector(kbSet:specifier:)
                                                        get:@selector(kbRead:)
                                                     detail:nil cell:PSSwitchCell edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@(def) forKey:@"default"];
    [sp setProperty:kPost forKey:@"PostNotification"];
    return sp;
}

- (PSSpecifier *)kbButton:(NSString *)title action:(SEL)action {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:title target:self
                                                        set:nil get:nil detail:nil
                                                       cell:PSButtonCell edit:nil];
    [sp setProperty:NSStringFromSelector(action) forKey:@"action"];
    sp.target = self;
    return sp;
}

- (PSSpecifier *)kbSlider:(NSString *)title key:(NSString *)key min:(double)mn max:(double)mx
                      def:(double)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:title target:self
                                                        set:@selector(kbSet:specifier:)
                                                        get:@selector(kbRead:)
                                                     detail:nil cell:PSSliderCell edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:@(mn) forKey:@"min"];
    [sp setProperty:@(mx) forKey:@"max"];
    [sp setProperty:@(def) forKey:@"default"];
    return sp;
}

- (PSSpecifier *)kbText:(NSString *)title key:(NSString *)key def:(NSString *)def {
    PSSpecifier *sp = [PSSpecifier preferenceSpecifierNamed:title target:self
                                                        set:@selector(kbSet:specifier:)
                                                        get:@selector(kbRead:)
                                                     detail:nil cell:PSEditTextCell edit:nil];
    [sp setProperty:key forKey:@"key"];
    [sp setProperty:def ?: @"" forKey:@"default"];
    [sp setProperty:@YES forKey:@"isDecimalPad"];
    return sp;
}

- (NSString *)kbActionName:(NSString *)ident {
    if (ident.length == 0 || [ident isEqualToString:@"none"]) return @"未设置";
    return KBActionTitle(ident);
}

- (NSString *)kbSlotTitle:(NSString *)key {
    int r = [key characterAtIndex:1] - '0';
    int c = [key characterAtIndex:3] - '0';
    NSString *cur = KBGet(key) ?: KBActionDefaultForSlot(r, c);
    return [NSString stringWithFormat:@"第%d行第%d个：%@", r, c, [self kbActionName:cur]];
}

- (NSArray *)specifiers {
    if (_specifiers != nil) return _specifiers;
    NSMutableArray *s = [NSMutableArray array];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"总开关"]];
    [s addObject:[self kbSwitch:@"开启键盘 Dock 栏" key:@"enabled" def:YES]];
    [s addObject:[self kbSwitch:@"隐藏地球和听写图标" key:@"hideGlobeMic" def:YES]];
    [s addObject:[self kbSwitch:@"隐藏听写键盘图标" key:@"hideDictation" def:YES]];
    [s addObject:[self kbSwitch:@"按钮显示图标" key:@"useIcons" def:YES]];
    PSSpecifier *rows = [self kbSlider:@"显示行数" key:@"rows" min:1 max:3 def:2];
    [s addObject:rows];

    for (int r = 1; r <= 3; r++) {
        PSSpecifier *g = [PSSpecifier groupSpecifierWithName:
            [NSString stringWithFormat:@"第 %d 行按钮", r]];
        [g setProperty:@"点一行选择该位置的功能；选“不使用”则留空。" forKey:@"footerText"];
        [s addObject:g];
        for (int c = 1; c <= 5; c++) {
            NSString *key = [NSString stringWithFormat:@"r%dc%d", r, c];
            PSSpecifier *sp = [self kbButton:[self kbSlotTitle:key] action:@selector(pickSlot:)];
            [sp setProperty:key forKey:@"slotKey"];
            [s addObject:sp];
        }
    }

    [s addObject:[PSSpecifier groupSpecifierWithName:@"剪贴板历史"]];
    PSSpecifier *monitor = [self kbSwitch:@"监听剪贴板" key:@"monitorClipboard" def:YES];
    [monitor setProperty:@"复制文本后自动记入历史，点“历史”按钮即可插入。" forKey:@"footerText"];
    [s addObject:monitor];
    [s addObject:[self kbSlider:@"历史记录条数" key:@"historyLimit" min:20 max:500 def:150]];
    [s addObject:[self kbButton:[NSString stringWithFormat:@"清空历史记录（%lu 条）",
                                 (unsigned long)KBHistory().count] action:@selector(clearHistory:)]];
    [s addObject:[self kbText:@"排除应用（逗号分隔 Bundle ID）" key:@"excludeApps" def:@""]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"常用语"]];
    for (int g = 1; g <= 10; g++) {
        NSString *name = KBPhraseGroupName(g) ?: [NSString stringWithFormat:@"第 %d 组", g];
        NSString *title = [NSString stringWithFormat:@"%@（%lu 条）", name,
                           (unsigned long)KBPhraseGroup(g).count];
        PSSpecifier *sp = [self kbButton:title action:@selector(editGroup:)];
        [sp setProperty:@(g) forKey:@"groupIndex"];
        [s addObject:sp];
    }

    [s addObject:[PSSpecifier groupSpecifierWithName:@"尺寸"]];
    [s addObject:[self kbSlider:@"按钮宽度" key:@"btnWidth" min:24 max:80 def:44]];
    [s addObject:[self kbSlider:@"按钮高度" key:@"btnHeight" min:18 max:60 def:32]];
    [s addObject:[self kbSlider:@"圆角半径" key:@"radius" min:0 max:20 def:5]];
    [s addObject:[self kbSlider:@"图标大小" key:@"iconSize" min:8 max:30 def:16]];
    [s addObject:[self kbSlider:@"标题字号" key:@"fontSize" min:8 max:18 def:11]];
    [s addObject:[self kbSwitch:@"标题使用粗体" key:@"bold" def:NO]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"位置"]];
    PSSpecifier *posFooter = [PSSpecifier groupSpecifierWithName:@""];
    [posFooter setProperty:@"上下位移为负数时按钮栏上移（会盖住键盘底部）。" forKey:@"footerText"];
    [s addObject:[self kbSlider:@"分组列表上下位移" key:@"offsetY" min:-40 max:40 def:0]];
    [s addObject:[self kbSlider:@"分组列表左右位移" key:@"offsetX" min:-40 max:40 def:0]];
    [s addObject:posFooter];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"颜色"]];
    PSSpecifier *colorFooter = [PSSpecifier groupSpecifierWithName:@""];
    [colorFooter setProperty:@"填 #RRGGBB；留空表示跟随系统自动配色。" forKey:@"footerText"];
    [s addObject:colorFooter];
    [s addObject:[self kbText:@"背景颜色" key:@"bgColor" def:@""]];
    [s addObject:[self kbText:@"文字颜色" key:@"textColor" def:@""]];
    [s addObject:[self kbText:@"边框颜色" key:@"borderColor" def:@""]];
    [s addObject:[self kbText:@"暗黑模式 背景颜色" key:@"bgColorDark" def:@""]];
    [s addObject:[self kbText:@"暗黑模式 文字颜色" key:@"textColorDark" def:@""]];
    [s addObject:[self kbText:@"暗黑模式 边框颜色" key:@"borderColorDark" def:@""]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@"主题"]];
    PSSpecifier *themeFooter = [PSSpecifier groupSpecifierWithName:@""];
    [themeFooter setProperty:@"保存当前尺寸、颜色和按钮布局为一套主题，之后可一键切换。" forKey:@"footerText"];
    [s addObject:themeFooter];
    [s addObject:[self kbButton:@"保存当前为主题…" action:@selector(saveTheme:)]];
    [s addObject:[self kbButton:@"选择主题" action:@selector(pickTheme:)]];
    [s addObject:[self kbButton:@"删除主题" action:@selector(deleteTheme:)]];

    [s addObject:[PSSpecifier groupSpecifierWithName:@""]];
    [s addObject:[self kbButton:@"恢复默认设置" action:@selector(resetAll:)]];

    _specifiers = s;
    return _specifiers;
}

NSDictionary *KBStyleDefaults(void) {
    return @{@"btnWidth": @44, @"btnHeight": @32, @"radius": @5, @"fontSize": @11, @"iconSize": @16};
}

#pragma mark - preference plumbing

- (id)kbRead:(PSSpecifier *)specifier {
    id v = KBGet([specifier propertyForKey:@"key"]);
    return v ?: [specifier propertyForKey:@"default"];
}

- (void)kbSet:(id)value specifier:(PSSpecifier *)specifier {
    KBSet([specifier propertyForKey:@"key"], value);
    [self reloadSpecifiers];
}

#pragma mark - actions

- (void)kbAlert:(NSString *)title options:(NSArray *)options titles:(NSArray *)titles
        current:(id)current handler:(void (^)(id))handler {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:nil
                                                           preferredStyle:UIAlertControllerStyleAlert];
    for (NSUInteger i = 0; i < options.count; i++) {
        id opt = options[i];
        NSString *t = titles ? titles[i] : [opt description];
        BOOL on = current && [[opt description] isEqualToString:[current description]];
        NSString *label = on ? [NSString stringWithFormat:@"✓ %@", t] : t;
        [ac addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) { handler(opt); }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)pickRows:(PSSpecifier *)sender {
    [self kbAlert:@"显示行数" options:@[@1, @2, @3] titles:@[@"1 行", @"2 行", @"3 行"]
          current:KBGet(@"rows") ?: @2 handler:^(id v) {
        KBSet(@"rows", v);
        [self reloadSpecifiers];
    }];
}

- (void)pickSlot:(PSSpecifier *)sender {
    NSString *key = [sender propertyForKey:@"slotKey"];
    NSMutableArray *opts = [KBActionIdentifiers() mutableCopy];
    [opts insertObject:@"none" atIndex:0];
    NSMutableArray *titles = [KBActionTitles() mutableCopy];
    [titles insertObject:@"不使用" atIndex:0];
    [self kbAlert:[NSString stringWithFormat:@"选择 %@ 的功能", key] options:opts titles:titles
          current:KBGet(key) handler:^(id v) {
        KBSet(key, v);
        [self reloadSpecifiers];
    }];
}

- (void)pickNumber:(PSSpecifier *)sender {
    NSString *key = [sender propertyForKey:@"slotKey"];
    NSArray *opts = [sender propertyForKey:@"options"];
    [self kbAlert:[sender name] options:opts titles:nil current:KBGet(key) handler:^(id v) {
        KBSet(key, v);
        [self reloadSpecifiers];
    }];
}

- (void)pickHistoryLimit:(PSSpecifier *)sender {
    [self kbAlert:@"历史记录条数" options:@[@50, @100, @150, @200, @300, @500] titles:nil
          current:KBGet(@"historyLimit") ?: @150 handler:^(id v) {
        KBSet(@"historyLimit", v);
        [self reloadSpecifiers];
    }];
}

- (void)clearHistory:(PSSpecifier *)sender {
    KBHistoryClear();
    [self reloadSpecifiers];
}

- (void)editGroup:(PSSpecifier *)sender {
    NSInteger g = [[sender propertyForKey:@"groupIndex"] integerValue];
    KBPromptEditorController *vc = [[KBPromptEditorController alloc] initWithGroup:g];
    __weak typeof(self) weakSelf = self;
    vc.onSaved = ^{ [weakSelf reloadSpecifiers]; };
    [self.navigationController pushViewController:vc animated:YES];
}

- (NSArray<NSString *> *)kbThemeKeys {
    NSMutableArray *keys = [NSMutableArray arrayWithArray:@[
        @"rows", @"btnWidth", @"btnHeight", @"radius", @"iconSize", @"fontSize", @"bold",
        @"offsetX", @"offsetY", @"useIcons", @"hideGlobeMic", @"hideDictation",
        @"bgColor", @"textColor", @"borderColor",
        @"bgColorDark", @"textColorDark", @"borderColorDark"
    ]];
    for (int r = 1; r <= 3; r++) {
        for (int c = 1; c <= 5; c++) [keys addObject:[NSString stringWithFormat:@"r%dc%d", r, c]];
    }
    return keys;
}

- (NSDictionary *)kbThemes {
    id v = KBGet(@"themes");
    return [v isKindOfClass:[NSDictionary class]] ? v : @{};
}

- (void)saveTheme:(PSSpecifier *)sender {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"保存主题"
                                                               message:@"给当前设置起个名字"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.placeholder = @"主题名称"; }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault
                                         handler:^(UIAlertAction *a) {
        NSString *name = [[ac.textFields.firstObject.text ?: @""
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] copy];
        if (name.length == 0) return;
        NSMutableDictionary *snap = [NSMutableDictionary dictionary];
        for (NSString *k in [self kbThemeKeys]) {
            id v = KBGet(k);
            if (v) snap[k] = v;
        }
        NSMutableDictionary *all = [[self kbThemes] mutableCopy];
        all[name] = snap;
        KBSet(@"themes", all);
        [self reloadSpecifiers];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)pickTheme:(PSSpecifier *)sender {
    NSDictionary *all = [self kbThemes];
    if (all.count == 0) {
        [self kbAlert:@"还没有保存的主题" options:@[@"好"] titles:nil current:nil handler:^(id v) {}];
        return;
    }
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [self kbAlert:@"选择主题" options:names titles:nil current:nil handler:^(id name) {
        NSDictionary *snap = all[name];
        for (NSString *k in snap) KBSet(k, snap[k]);
        [self reloadSpecifiers];
    }];
}

- (void)deleteTheme:(PSSpecifier *)sender {
    NSDictionary *all = [self kbThemes];
    if (all.count == 0) {
        [self kbAlert:@"还没有保存的主题" options:@[@"好"] titles:nil current:nil handler:^(id v) {}];
        return;
    }
    NSArray *names = [all.allKeys sortedArrayUsingSelector:@selector(compare:)];
    [self kbAlert:@"删除主题" options:names titles:nil current:nil handler:^(id name) {
        NSMutableDictionary *m = [all mutableCopy];
        [m removeObjectForKey:name];
        KBSet(@"themes", m);
        [self reloadSpecifiers];
    }];
}

- (void)resetAll:(PSSpecifier *)sender {
    CFStringRef d = (__bridge CFStringRef)KBDomain;
    NSArray *keys = @[@"enabled", @"hideGlobeMic", @"hideDictation", @"useIcons", @"rows",
                      @"btnWidth", @"btnHeight", @"radius", @"fontSize", @"iconSize", @"bold",
                      @"offsetX", @"offsetY", @"bgColor", @"textColor", @"borderColor",
                      @"monitorClipboard", @"historyLimit", @"excludeApps"];
    for (NSString *k in keys) {
        CFPreferencesSetValue((__bridge CFStringRef)k, NULL, d, kCFPreferencesCurrentUser,
                              kCFPreferencesAnyHost);
    }
    for (int r = 1; r <= 3; r++) {
        for (int c = 1; c <= 5; c++) {
            NSString *k = [NSString stringWithFormat:@"r%dc%d", r, c];
            CFPreferencesSetValue((__bridge CFStringRef)k, NULL, d, kCFPreferencesCurrentUser,
                                  kCFPreferencesAnyHost);
        }
    }
    CFPreferencesSynchronize(d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    notify_post(kPost.UTF8String);
    [self reloadSpecifiers];
}

@end
