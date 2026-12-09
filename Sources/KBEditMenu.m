//
//  KBEditMenu.m
//  选中文本后的系统编辑菜单里插入「常用语」子菜单。
//  走公开的 -[UIResponder buildMenuWithBuilder:]，不依赖任何私有类。
//

#import "KBDock.h"
#import <objc/runtime.h>

static void (*kOrigBuildMenu)(id, SEL, id);

static void KBHookedBuildMenu(id self, SEL _cmd, id<UIMenuBuilder> builder) {
    if (kOrigBuildMenu) kOrigBuildMenu(self, _cmd, builder);
    if (builder == nil) return;
    if (![(id)builder respondsToSelector:@selector(menuForIdentifier:)]) return;
    if ([(id)builder menuForIdentifier:@"com.apelin.keyboarddock.phrases"]) return;

    NSMutableArray<UIMenu *> *submenus = [NSMutableArray array];
    for (int i = 1; i <= 10; i++) {
        NSArray<NSString *> *items = KBPhraseGroup(i);
        if (items.count == 0) continue;

        NSMutableArray<UIAction *> *acts = [NSMutableArray array];
        NSInteger n = 0;
        for (NSString *text in items) {
            if (![text isKindOfClass:[NSString class]] || text.length == 0) continue;
            NSString *title = text.length > 16 ? [[text substringToIndex:16] stringByAppendingString:@"…"] : text;
            [acts addObject:[UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) {
                KBInsertText(text);
            }]];
            if (++n >= 8) break;
        }
        if (acts.count == 0) continue;

        NSString *name = KBPhraseGroupName(i) ?: [NSString stringWithFormat:@"常用语%d", i];
        [submenus addObject:[UIMenu menuWithTitle:name image:nil identifier:nil options:0 children:acts]];
    }
    if (submenus.count == 0) return;

    UIMenu *root = [UIMenu menuWithTitle:@"常用语"
                                   image:[UIImage systemImageNamed:@"text.bubble"]
                              identifier:@"com.apelin.keyboarddock.phrases"
                                 options:0
                                children:submenus];
    @try {
        [builder insertChildMenu:root atStartOfMenuForIdentifier:UIMenuStandardEdit];
    } @catch (NSException *e) {
        // 某些 App 的菜单构建器不接受插入，忽略即可
    }
}

void KBEditMenuInstall(void) {
    Method m = class_getInstanceMethod([UIResponder class], @selector(buildMenuWithBuilder:));
    if (m) kOrigBuildMenu = (void (*)(id, SEL, id))method_setImplementation(m, (IMP)KBHookedBuildMenu);
}
