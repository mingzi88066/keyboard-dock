//
//  KBClipboard.m
//  复制即记录：拦截 UIPasteboard 的写入，而不是去读剪贴板。
//  读 generalPasteboard.string 会触发 iOS 16 的"已从其他 App 粘贴"提示，
//  在写入侧记录既没有提示，也不受 App 沙盒限制。
//

#import "KBDock.h"
#import <objc/runtime.h>

static IMP kOrigSetString;
static IMP kOrigSetStrings;
static IMP kOrigSetItems;

static BOOL KBIsGeneralPasteboard(id pb) {
    return pb != nil && pb == [UIPasteboard generalPasteboard];
}

static void KBCapture(NSString *text) {
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return;
    if (!KBSettingsMonitorClipboard()) return;
    if (KBInExcludedApp()) return;
    if (text.length > 20000) text = [text substringToIndex:20000];
    KBHistoryRecord(text);
}

static void KBHookedSetString(id self, SEL _cmd, NSString *value) {
    if (kOrigSetString) ((void (*)(id, SEL, id))kOrigSetString)(self, _cmd, value);
    if (KBIsGeneralPasteboard(self)) KBCapture(value);
}

static void KBHookedSetStrings(id self, SEL _cmd, NSArray *values) {
    if (kOrigSetStrings) ((void (*)(id, SEL, id))kOrigSetStrings)(self, _cmd, values);
    if (KBIsGeneralPasteboard(self)) {
        for (id v in values) {
            if ([v isKindOfClass:[NSString class]] && [v length]) { KBCapture(v); break; }
        }
    }
}

static void KBHookedSetItems(id self, SEL _cmd, NSArray *items) {
    if (kOrigSetItems) ((void (*)(id, SEL, id))kOrigSetItems)(self, _cmd, items);
    if (!KBIsGeneralPasteboard(self)) return;
    for (id item in items) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        for (id key in [(NSDictionary *)item allKeys]) {
            id v = ((NSDictionary *)item)[key];
            if ([v isKindOfClass:[NSString class]] && [v length]) { KBCapture(v); return; }
        }
    }
}

void KBClipboardInstall(void) {
    Class pb = objc_getClass("UIPasteboard");
    if (pb == Nil) return;

    Method m = class_getInstanceMethod(pb, @selector(setString:));
    if (m) kOrigSetString = method_setImplementation(m, (IMP)KBHookedSetString);

    m = class_getInstanceMethod(pb, @selector(setStrings:));
    if (m) kOrigSetStrings = method_setImplementation(m, (IMP)KBHookedSetStrings);

    m = class_getInstanceMethod(pb, @selector(setItems:));
    if (m) kOrigSetItems = method_setImplementation(m, (IMP)KBHookedSetItems);
}
