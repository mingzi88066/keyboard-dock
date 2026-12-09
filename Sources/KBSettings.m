#import "KBDock.h"

NSString *const KBDomain = @"com.apelin.keyboarddock";
NSString *const KBReloadNote = @"com.apelin.keyboarddock/reload";

static id KBValue(NSString *key) {
    CFStringRef k = (__bridge CFStringRef)key;
    CFStringRef d = (__bridge CFStringRef)KBDomain;
    id v = (__bridge_transfer id)CFPreferencesCopyValue(k, d, kCFPreferencesCurrentUser,
                                                       kCFPreferencesAnyHost);
    if (v == nil) {
        v = (__bridge_transfer id)CFPreferencesCopyValue(k, d, kCFPreferencesCurrentUser,
                                                         kCFPreferencesCurrentHost);
    }
    return v;
}

static double KBNum(NSString *key, double def) {
    id v = KBValue(key);
    return [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : def;
}

static BOOL KBBool(NSString *key, BOOL def) {
    id v = KBValue(key);
    return v ? [v boolValue] : def;
}

static UIColor *KBColor(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:[NSString class]] || hex.length < 6) return fallback;
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length == 3) {
        s = [NSString stringWithFormat:@"%c%c%c%c%c%c", [s characterAtIndex:0], [s characterAtIndex:0],
             [s characterAtIndex:1], [s characterAtIndex:1], [s characterAtIndex:2], [s characterAtIndex:2]];
    }
    unsigned int rgb = 0;
    if ([[NSScanner scannerWithString:s] scanHexInt:&rgb] == NO) return fallback;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

static const char *const kActions[] = {
    "selectall", "mark", "copy", "cut", "paste", "delete", "clear", "closekbd",
    "undo", "redo", "cursorleft", "cursorright", "inputmode", "dictate",
    "newline", "textstart", "textend", "history",
    "textgroup1", "textgroup2", "textgroup3", "textgroup4", "textgroup5",
    "textgroup6", "textgroup7", "textgroup8", "textgroup9", "textgroup10",
};
static const char *const kTitles[] = {
    "全选", "标记", "复制", "剪切", "粘贴", "退格", "清空", "关闭",
    "撤销", "重做", "左移", "右移", "输入法", "听写",
    "换行", "文首", "文末", "历史",
    "常用语1", "常用语2", "常用语3", "常用语4", "常用语5",
    "常用语6", "常用语7", "常用语8", "常用语9", "常用语10",
};
static const char *const kSymbols[] = {
    "text.cursor", "flag", "doc.on.doc", "scissors", "doc.on.clipboard", "delete.left",
    "xmark.circle", "keyboard.chevron.compact.down", "arrow.uturn.backward",
    "arrow.uturn.forward", "arrow.left", "arrow.right", "globe", "mic",
    "return", "arrow.up.to.line", "arrow.down.to.line", "clock.arrow.circlepath",
    "chevron.left.forwardslash.chevron.right", "chevron.left.forwardslash.chevron.right",
    "chevron.left.forwardslash.chevron.right", "chevron.left.forwardslash.chevron.right",
    "chevron.left.forwardslash.chevron.right", "chevron.left.forwardslash.chevron.right",
    "chevron.left.forwardslash.chevron.right", "chevron.left.forwardslash.chevron.right",
    "chevron.left.forwardslash.chevron.right", "chevron.left.forwardslash.chevron.right",
    "chevron.left.forwardslash.chevron.right",
};

static const int kActionCount = (int)(sizeof(kActions) / sizeof(kActions[0]));

NSString *KBActionTitle(NSString *action) {
    if ([action hasPrefix:@"textgroup"]) {
        NSString *n = KBPhraseGroupName([[action substringFromIndex:9] intValue]);
        if (n.length) return n;
    }
    for (int i = 0; i < kActionCount; i++) {
        if ([action isEqualToString:@(kActions[i])]) return @(kTitles[i]);
    }
    return action ?: @"";
}

NSString *KBActionSymbol(NSString *action) {
    for (int i = 0; i < kActionCount; i++) {
        if ([action isEqualToString:@(kActions[i])]) return @(kSymbols[i]);
    }
    return nil;
}

NSArray<NSString *> *KBActionIdentifiers(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < kActionCount; i++) [a addObject:@(kActions[i])];
    return a;
}

NSArray<NSString *> *KBActionTitles(void) {
    NSMutableArray *a = [NSMutableArray array];
    for (int i = 0; i < kActionCount; i++) [a addObject:@(kTitles[i])];
    return a;
}

static NSArray<NSString *> *KBRowFor(int n, NSArray<NSString *> *def) {
    NSMutableArray *out = [NSMutableArray array];
    BOOL any = NO;
    for (int c = 1; c <= 5; c++) {
        NSString *key = [NSString stringWithFormat:@"r%dc%d", n, c];
        id v = KBValue(key);
        if (v != nil) any = YES;
        if ([v isKindOfClass:[NSString class]] && [v length] && ![v isEqualToString:@"none"]) {
            [out addObject:v];
        }
    }
    return any ? out : def;
}

NSArray<NSArray<NSString *> *> *KBActionRows(void) {
    return @[
        KBRowFor(1, @[@"selectall", @"copy", @"paste", @"undo", @"dictate"]),
        KBRowFor(2, @[@"textgroup1", @"history", @"cursorleft", @"cursorright", @"closekbd"]),
        KBRowFor(3, @[@"mark", @"delete", @"clear", @"redo", @"textend"]),
    ];
}

NSString *KBActionDefaultForSlot(int r, int c) {
    NSArray<NSArray<NSString *> *> *defs = @[
        @[@"selectall", @"copy", @"paste", @"undo", @"dictate"],
        @[@"textgroup1", @"history", @"cursorleft", @"cursorright", @"closekbd"],
        @[@"mark", @"delete", @"clear", @"redo", @"textend"],
    ];
    if (r < 1 || r > 3 || c < 1 || c > 5) return @"none";
    return defs[r - 1][c - 1];
}

KBStyle KBSettingsLoad(void) {
    KBStyle s;
    s.enabled = KBBool(@"enabled", YES);
    s.hideGlobeMic = KBBool(@"hideGlobeMic", YES);
    s.rows = (int)KBNum(@"rows", 2);
    if (s.rows < 1) s.rows = 1;
    if (s.rows > 3) s.rows = 3;
    s.btnW = KBNum(@"btnWidth", 44);
    s.btnH = KBNum(@"btnHeight", 32);
    s.radius = KBNum(@"radius", 5);
    s.iconSize = KBNum(@"iconSize", 16);
    s.fontSize = KBNum(@"fontSize", 11);
    s.offsetX = KBNum(@"offsetX", 0);
    s.offsetY = KBNum(@"offsetY", 0);
    s.hideDictation = KBBool(@"hideDictation", YES);
    s.bold = KBBool(@"bold", NO);
    s.useIcons = KBBool(@"useIcons", YES);
    NSString *bg = KBValue(@"bgColor");
    NSString *bd = KBValue(@"borderColor");
    NSString *fg = KBValue(@"textColor");
    s.bgColor = KBColor(bg, [UIColor colorWithWhite:1.0 alpha:0.0]);
    s.borderColor = KBColor(bd, [UIColor colorWithWhite:0.55 alpha:0.35]);
    s.textColor = KBColor(fg, nil);
    return s;
}

BOOL KBSettingsMonitorClipboard(void) {
    return KBBool(@"monitorClipboard", YES);
}

KBStyle KBSettingsLoadForDark(BOOL dark) {
    KBStyle s = KBSettingsLoad();
    NSString *bg = dark ? KBValue(@"bgColorDark") : nil;
    NSString *bd = dark ? KBValue(@"borderColorDark") : nil;
    NSString *fg = dark ? KBValue(@"textColorDark") : nil;
    if ([bg isKindOfClass:[NSString class]] && bg.length) s.bgColor = KBColor(bg, s.bgColor);
    if ([bd isKindOfClass:[NSString class]] && bd.length) s.borderColor = KBColor(bd, s.borderColor);
    if ([fg isKindOfClass:[NSString class]] && fg.length) s.textColor = KBColor(fg, s.textColor);
    return s;
}
