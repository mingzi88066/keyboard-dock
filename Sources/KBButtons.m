#import "KBButtons.h"

static id BGet(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void BSet(NSString *key, id value) {
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                          (__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                          kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)KBDomain, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
}

@implementation KBButton

+ (instancetype)fromDictionary:(NSDictionary *)d {
    KBButton *b = [[KBButton alloc] init];
    b.type = [d[@"type"] isKindOfClass:[NSString class]] ? d[@"type"] : @"action";
    b.action = [d[@"action"] isKindOfClass:[NSString class]] ? d[@"action"] : @"";
    b.group = [d[@"group"] respondsToSelector:@selector(integerValue)] ? [d[@"group"] integerValue] : 1;
    b.title = [d[@"title"] isKindOfClass:[NSString class]] ? d[@"title"] : @"";
    b.iconType = [d[@"iconType"] isKindOfClass:[NSString class]] ? d[@"iconType"] : @"sym";
    b.icon = [d[@"icon"] isKindOfClass:[NSString class]] ? d[@"icon"] : @"";
    b.style = [d[@"style"] isKindOfClass:[NSDictionary class]] ? d[@"style"] : @{};
    return b;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"type"] = self.type ?: @"action";
    if (self.action.length) d[@"action"] = self.action;
    if (self.type != nil && [self.type isEqualToString:@"group"]) d[@"group"] = @(self.group);
    if (self.title.length) d[@"title"] = self.title;
    d[@"iconType"] = self.iconType ?: @"sym";
    if (self.icon.length) d[@"icon"] = self.icon;
    if (self.style.count) d[@"style"] = self.style;
    return d;
}

- (NSString *)resolvedAction {
    if ([self.type isEqualToString:@"group"]) {
        return [NSString stringWithFormat:@"textgroup%ld", (long)MAX(1, self.group)];
    }
    return self.action.length ? self.action : nil;
}

@end

static KBButton *B(NSString *action, NSString *title, NSString *icon) {
    KBButton *b = [[KBButton alloc] init];
    b.type = @"action";
    b.action = action;
    b.title = title ?: @"";
    b.iconType = icon.length ? @"sym" : @"none";
    b.icon = icon ?: @"";
    b.group = 1;
    b.style = @{};
    return b;
}

NSArray<KBButton *> *KBDefaultButtons(void) {
    KBButton *code = [[KBButton alloc] init];
    code.type = @"group";
    code.group = 1;
    code.title = @"";
    code.iconType = @"none";
    code.icon = @"";
    code.style = @{};
    return @[
        B(@"selectall", @"全选", @"text.cursor"),
        code,
        B(@"copy", @"复制", @"doc.on.doc"),
        B(@"history", @"历史", @"circle.grid.3x3.fill"),
        B(@"paste", @"粘贴", @"doc.on.clipboard"),
        B(@"cursorleft", @"左移", @"arrow.left.circle"),
        B(@"undo", @"撤销", @"arrow.uturn.backward"),
        B(@"cursorright", @"右移", @"arrow.right.circle"),
        B(@"dictate", @"听写", @"mic"),
        B(@"closekbd", @"关闭", @"keyboard.chevron.compact.down"),
    ];
}

NSArray<KBButton *> *KBButtons(void) {
    id v = BGet(@"buttons");
    NSMutableArray<KBButton *> *out = [NSMutableArray array];
    if ([v isKindOfClass:[NSArray class]]) {
        for (id item in v) {
            if ([item isKindOfClass:[NSDictionary class]]) {
                [out addObject:[KBButton fromDictionary:item]];
            }
        }
    }
    if (out.count == 0) return KBDefaultButtons();
    return out;
}

void KBSetButtons(NSArray<KBButton *> *buttons) {
    NSMutableArray *arr = [NSMutableArray array];
    for (KBButton *b in buttons) [arr addObject:[b dictionary]];
    BSet(@"buttons", arr);
}

NSInteger KBButtonMaxRows(void) {
    NSInteger rows = (NSInteger)KBSettingsLoad().rows;
    if (rows < 1) rows = 1;
    if (rows > 3) rows = 3;
    return rows;
}

static UIColor *BColor(NSString *raw, BOOL dark, UIColor *fallback) {
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return fallback;
    NSArray<NSString *> *parts = [raw componentsSeparatedByString:@"|"];
    NSString *hex = nil;
    if (parts.count >= 2) {
        hex = dark ? parts[0] : parts[1];
        if (hex.length == 0) hex = dark ? parts[1] : parts[0];
    } else {
        hex = parts[0];
    }
    NSString *s = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (s.length != 6) return fallback;
    unsigned int rgb = 0;
    if (![[NSScanner scannerWithString:s] scanHexInt:&rgb]) return fallback;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

KBStyle KBButtonStyle(KBButton *button, KBStyle base, BOOL dark) {
    KBStyle s = base;
    NSDictionary *d = button.style ?: @{};
    if (d[@"w"]) s.btnW = [d[@"w"] doubleValue];
    if (d[@"h"]) s.btnH = [d[@"h"] doubleValue];
    if (d[@"radius"]) s.radius = [d[@"radius"] doubleValue];
    if (d[@"iconSize"]) s.iconSize = [d[@"iconSize"] doubleValue];
    if (d[@"font"]) s.fontSize = [d[@"font"] doubleValue];
    if (d[@"bold"]) s.bold = [d[@"bold"] boolValue];
    if (d[@"alpha"]) {
        double a = [d[@"alpha"] doubleValue] / 100.0;
        s.bgColor = [s.bgColor colorWithAlphaComponent:a];
    }
    s.bgColor = BColor(d[@"bg"], dark, s.bgColor);
    s.borderColor = BColor(d[@"bd"], dark, s.borderColor);
    s.textColor = BColor(d[@"fg"], dark, s.textColor);
    return s;
}

NSInteger KBButtonRowCount(void) {
    NSInteger total = (NSInteger)KBButtons().count;
    NSInteger rows = (total + 4) / 5;
    NSInteger maxRows = KBButtonMaxRows();
    if (rows > maxRows) rows = maxRows;
    if (rows < 1) rows = 1;
    return rows;
}

CGFloat KBButtonRowHeight(KBStyle base, BOOL dark, NSInteger row) {
    NSArray<KBButton *> *all = KBButtons();
    CGFloat h = base.btnH;
    for (NSInteger i = row * 5; i < MIN((row + 1) * 5, (NSInteger)all.count); i++) {
        KBStyle s = KBButtonStyle(all[(NSUInteger)i], base, dark);
        if (s.btnH > h) h = s.btnH;
    }
    return h;
}

CGFloat KBBarNeededHeight(KBStyle base, BOOL dark) {
    NSInteger rows = KBButtonRowCount();
    CGFloat total = 6.0;
    for (NSInteger r = 0; r < rows; r++) {
        total += KBButtonRowHeight(base, dark, r) + (r ? 4.0 : 0.0);
    }
    return total;
}
