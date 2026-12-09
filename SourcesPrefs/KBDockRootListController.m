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
    [s addObject:[self kbSwitch:@"按钮显示图标" key:@"useIcons" def:YES]];
    PSSpecifier *rows = [self kbButton:[NSString stringWithFormat:@"显示行数：%@",
                                        KBGet(@"rows") ?: @2] action:@selector(pickRows:)];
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
    [s addObject:[self kbButton:[NSString stringWithFormat:@"历史记录条数：%@",
                                 KBGet(@"historyLimit") ?: @150] action:@selector(pickHistoryLimit:)]];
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

    [s addObject:[PSSpecifier groupSpecifierWithName:@"按钮外观"]];
    NSDictionary *sizes = @{@"btnWidth": @[@36, @40, @44, @48, @52, @56],
                            @"btnHeight": @[@26, @28, @30, @32, @36, @40],
                            @"radius": @[@0, @3, @5, @8, @12],
                            @"fontSize": @[@9, @10, @11, @12, @13, @14],
                            @"iconSize": @[@12, @14, @16, @18, @20]};
    NSArray *names = @[@"btnWidth", @"btnHeight", @"radius", @"fontSize", @"iconSize"];
    NSArray *titles = @[@"按钮宽度", @"按钮高度", @"圆角半径", @"标题字号", @"图标大小"];
    for (NSUInteger i = 0; i < names.count; i++) {
        NSString *key = names[i];
        id cur = KBGet(key) ?: [[KBStyleDefaults() objectForKey:key] description];
        PSSpecifier *sp = [self kbButton:[NSString stringWithFormat:@"%@：%@", titles[i], cur ?: @"-"]
                                  action:@selector(pickNumber:)];
        [sp setProperty:key forKey:@"slotKey"];
        [sp setProperty:sizes[key] forKey:@"options"];
        [s addObject:sp];
    }
    [s addObject:[self kbSwitch:@"标题使用粗体" key:@"bold" def:NO]];
    [s addObject:[self kbText:@"背景颜色 (#RRGGBB)" key:@"bgColor" def:@""]];
    [s addObject:[self kbText:@"文字颜色 (#RRGGBB)" key:@"textColor" def:@""]];
    [s addObject:[self kbText:@"边框颜色 (#RRGGBB)" key:@"borderColor" def:@""]];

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

- (void)resetAll:(PSSpecifier *)sender {
    CFStringRef d = (__bridge CFStringRef)KBDomain;
    NSArray *keys = @[@"enabled", @"hideGlobeMic", @"useIcons", @"rows", @"btnWidth", @"btnHeight",
                      @"radius", @"fontSize", @"iconSize", @"bold", @"bgColor", @"textColor",
                      @"borderColor"];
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
