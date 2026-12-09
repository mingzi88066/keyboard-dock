#import "KBDock.h"

static id KBStoreGet(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)KBDomain,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void KBStoreSet(NSString *key, id value) {
    CFStringRef d = (__bridge CFStringRef)KBDomain;
    if (value == nil) {
        CFPreferencesSetValue((__bridge CFStringRef)key, NULL, d, kCFPreferencesCurrentUser,
                              kCFPreferencesAnyHost);
    } else {
        CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, d,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    }
    CFPreferencesSynchronize(d, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         (__bridge CFStringRef)KBReloadNote, NULL, NULL, true);
}

#pragma mark - excluded apps

NSArray<NSString *> *KBExcludedApps(void) {
    NSString *raw = KBStoreGet(@"excludeApps");
    if (![raw isKindOfClass:[NSString class]] || raw.length == 0) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *s in [raw componentsSeparatedByString:@","]) {
        NSString *t = [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (t.length) [out addObject:t];
    }
    return out;
}

BOOL KBInExcludedApp(void) {
    NSString *bid = [NSBundle mainBundle].bundleIdentifier;
    if (bid.length == 0) return NO;
    for (NSString *x in KBExcludedApps()) {
        if ([x caseInsensitiveCompare:bid] == NSOrderedSame) return YES;
    }
    return NO;
}

#pragma mark - clipboard history

static NSUInteger KBHistoryLimit(void) {
    id v = KBStoreGet(@"historyLimit");
    NSInteger n = [v respondsToSelector:@selector(integerValue)] ? [v integerValue] : 150;
    if (n < 1) n = 1;
    if (n > 500) n = 500;
    return (NSUInteger)n;
}

NSArray<NSString *> *KBHistory(void) {
    id v = KBStoreGet(@"hisList");
    if (![v isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (id s in v) {
        if ([s isKindOfClass:[NSString class]] && [s length]) [out addObject:s];
    }
    return out;
}

void KBHistoryClear(void) {
    KBStoreSet(@"hisList", @[]);
    KBStoreSet(@"hisMark", @0);
}

static void KBHistoryPush(NSString *text) {
    if (text.length == 0) return;
    NSMutableArray *list = [KBHistory() mutableCopy];
    [list removeObject:text];
    [list insertObject:text atIndex:0];
    NSUInteger limit = KBHistoryLimit();
    while (list.count > limit) [list removeLastObject];
    KBStoreSet(@"hisList", list);
}

/// Reads the general pasteboard and records it when it changed since last sync.
void KBHistorySync(void) {
    if (!KBSettingsMonitorClipboard() || KBInExcludedApp()) return;
    UIPasteboard *pb = [UIPasteboard generalPasteboard];
    if (pb == nil) return;
    NSInteger count = (NSInteger)pb.changeCount;
    NSInteger mark = [KBStoreGet(@"hisMark") integerValue];
    if (count == mark) return;
    KBStoreSet(@"hisMark", @(count));
    NSString *text = pb.string;
    if (text.length == 0) return;
    KBHistoryPush(text);
}

#pragma mark - phrases

NSString *KBPhraseGroupName(int idx) {
    id v = KBStoreGet([NSString stringWithFormat:@"pg%dn", idx]);
    return [v isKindOfClass:[NSString class]] && [v length] ? v : nil;
}

NSArray<NSString *> *KBPhraseGroup(int idx) {
    id v = KBStoreGet([NSString stringWithFormat:@"pg%dt", idx]);
    if (![v isKindOfClass:[NSString class]] || [v length] == 0) return @[];
    NSMutableArray *out = [NSMutableArray array];
    for (NSString *line in [v componentsSeparatedByString:@"\n"]) {
        NSString *t = [line stringByTrimmingCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        if (t.length) [out addObject:t];
    }
    return out;
}
