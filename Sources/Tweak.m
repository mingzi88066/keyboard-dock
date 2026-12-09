#import "KBDock.h"
#import "KBDockBar.h"
#import "KBButtons.h"
#import <objc/runtime.h>
#import <os/log.h>

static os_log_t KBLog(void) {
    static os_log_t log; static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create(KBDomain.UTF8String, "tweak"); });
    return log;
}

static void *kBarKey;
static void *kFingerprintKey;
static void *kAppliedKey;
static BOOL gKeyboardVisible;
static UIWindow *gOverlay;
static KBDockBar *gBar;

@interface KBOverlayWindow : UIWindow
@end
@implementation KBOverlayWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeFocused { return NO; }
@end

static UIWindowScene *KBScene(void) {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindowScene *fallback = nil;
    for (UIScene *sc in app.connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)sc;
        if (ws.activationState == UISceneActivationStateForegroundActive) return ws;
        if (fallback == nil) fallback = ws;
    }
    return fallback;
}

static NSString *KBFingerprint(KBStyle s, BOOL dark) {
    return [@[@(s.btnW), @(s.btnH), @(s.rows), @(s.radius), @(s.iconSize), @(s.fontSize),
             @(s.bold), @(s.hideGlobeMic), @(s.hideDictation), @(s.useIcons),
             @(s.offsetX), @(s.offsetY), @(dark), s.bgColor.description ?: @"-",
             s.borderColor.description ?: @"-", s.textColor.description ?: @"-"]
        componentsJoinedByString:@"|"];
}

static void KBCollectHosts(UIView *view, NSMutableArray<UIView *> *out) {
    if ([view isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) [out addObject:view];
    for (UIView *s in view.subviews) KBCollectHosts(s, out);
}

static NSArray<UIView *> *KBHosts(void) {
    NSMutableArray<UIView *> *hosts = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) KBCollectHosts(w, hosts);
    }
    return hosts;
}

/// The keyboard keys view: the tallest child of the input host that is not ours.
static UIView *KBKeysView(UIView *host) {
    UIView *best = nil;
    CGFloat bestH = 0;
    for (UIView *s in host.subviews) {
        if ([s isKindOfClass:[KBDockBar class]]) continue;
        if ([NSStringFromClass([s class]) isEqualToString:@"UIKeyboardDockView"]) continue;
        if (s.frame.size.height > bestH) { bestH = s.frame.size.height; best = s; }
    }
    return best;
}

static void KBHideDockItems(UIView *host, BOOL hideDictation) {
    for (UIView *s in host.subviews) {
        if (![NSStringFromClass([s class]) isEqualToString:@"UIKeyboardDockView"]) continue;
        NSMutableArray<UIView *> *items = [NSMutableArray array];
        for (UIView *item in s.subviews) {
            if ([NSStringFromClass([item class]) containsString:@"DockItem"]) [items addObject:item];
        }
        for (NSUInteger i = 0; i < items.count; i++) {
            if (i == items.count - 1 && !hideDictation) continue;
            items[i].hidden = YES;
            items[i].alpha = 0.0;
        }
    }
}

static void KBEnsureOverlay(void) {
    if (gOverlay != nil) return;
    UIWindowScene *scene = KBScene();
    if (scene == nil) return;
    gOverlay = [[KBOverlayWindow alloc] initWithWindowScene:scene];
    gOverlay.windowLevel = UIWindowLevelAlert + 500;
    gOverlay.backgroundColor = [UIColor clearColor];
    gOverlay.hidden = YES;
    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor clearColor];
    gOverlay.rootViewController = vc;
    gBar = [[KBDockBar alloc] initWithFrame:CGRectZero];
    [vc.view addSubview:gBar];
}

static void KBHideBar(void) {
    gOverlay.hidden = YES;
}

static void KBShowBar(CGFloat height, CGFloat width, KBStyle style, BOOL dark) {
    KBEnsureOverlay();
    if (gOverlay == nil) return;
    CGFloat screenH = 0;
    UIWindowScene *scene = KBScene();
    if (scene != nil) screenH = scene.coordinateSpace.bounds.size.height;
    if (screenH < 1) screenH = [UIScreen mainScreen].bounds.size.height;
    if (screenH < 1) screenH = gOverlay.bounds.size.height;
    CGFloat y = screenH - height + style.offsetY;
    if (y < 0) y = 0;
    if (y + height > screenH) y = screenH - height;
    gOverlay.frame = CGRectMake(0, y, width, height);
    gBar.frame = CGRectMake(0, 0, width, height);

    NSString *fp = KBFingerprint(style, dark);
    if (![fp isEqualToString:objc_getAssociatedObject(gBar, kFingerprintKey) ?: @""]) {
        [gBar reloadWithStyle:style dark:dark];
        objc_setAssociatedObject(gBar, kFingerprintKey, fp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        os_log(KBLog(), "bar built h=%.0f w=%.0f y=%.0f rows=%d prog=%{public}s",
               height, width, y, gBar.rowsUsed, getprogname());
    }
    gOverlay.hidden = NO;
}

static void KBUpdate(UIView *host) {
    if (host == nil) return;
    KBStyle style = KBSettingsLoadForDark(host.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    BOOL dark = (host.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);

    if (!style.enabled || KBInExcludedApp() || !gKeyboardVisible) {
        KBHideBar();
        return;
    }

    NSInteger rows = KBButtonRowCount();
    CGFloat needed = KBBarNeededHeight(style, dark);
    (void)rows;
    if (needed < 20) { KBHideBar(); return; }

    UIView *keys = KBKeysView(host);
    CGFloat hostH = host.bounds.size.height;
    CGFloat keysH = keys ? keys.bounds.size.height : 0;
    CGFloat strip = hostH - keysH;
    if (keysH < 80 || hostH < 100) { KBHideBar(); return; }

    if (strip < needed) {
        CGFloat applied = [objc_getAssociatedObject(host, &kAppliedKey) doubleValue];
        CGFloat naturalStrip = strip - applied;
        CGFloat delta = MAX(0, needed - MAX(naturalStrip, 0));
        CGFloat shift = delta - applied;
        CGRect f = host.frame;
        f.origin.y -= shift;
        f.size.height += shift;
        host.frame = f;
        objc_setAssociatedObject(host, &kAppliedKey, @(delta), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    KBShowBar(needed, host.bounds.size.width, style, dark);
    if (style.hideGlobeMic) KBHideDockItems(host, style.hideDictation);
}

static void (*OrigHostLayout)(id, SEL);
static void HookedHostLayout(id self, SEL _cmd) {
    if (OrigHostLayout) OrigHostLayout(self, _cmd);
    @try {
        KBUpdate((UIView *)self);
    } @catch (NSException *e) {
        os_log(KBLog(), "layout exception %{public}s", e.reason.UTF8String);
    }
}

static void KBRefresh(void) {
    for (UIView *h in KBHosts()) {
        objc_setAssociatedObject(h, &kFingerprintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        KBUpdate(h);
    }
}

static void KBReload(CFNotificationCenterRef center, void *observer, CFStringRef name,
                     const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        objc_setAssociatedObject(gBar, kFingerprintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        KBRefresh();
    });
}

__attribute__((constructor)) static void TweakInitialize(void) {
    os_log(KBLog(), "ApelinLoaded %{public}s in %{public}s", APELIN_BUILD_ID, getprogname());

    KBClipboardInstall();
    KBEditMenuInstall();

    Class hostClass = objc_getClass("UIInputSetHostView");
    if (hostClass == Nil) return;
    // 不用 substrate：直接改 Method 的 IMP，rootless / roothide 都能用，也不依赖 libsubstrate
    Method hostMethod = class_getInstanceMethod(hostClass, @selector(layoutSubviews));
    if (hostMethod == NULL) return;
    OrigHostLayout = (void (*)(id, SEL))method_setImplementation(hostMethod, (IMP)HookedHostLayout);

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    NSOperationQueue *q = [NSOperationQueue mainQueue];
    [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:q
                usingBlock:^(NSNotification *n) {
        gKeyboardVisible = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ KBRefresh(); });
    }];
    [nc addObserverForName:UIKeyboardDidShowNotification object:nil queue:q
                usingBlock:^(NSNotification *n) {
        gKeyboardVisible = YES;
        KBRefresh();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ KBRefresh(); });
    }];
    [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:q
                usingBlock:^(NSNotification *n) {
        gKeyboardVisible = NO;
        KBHideBar();
    }];
    [nc addObserverForName:UIKeyboardDidHideNotification object:nil queue:q
                usingBlock:^(NSNotification *n) {
        gKeyboardVisible = NO;
        KBHideBar();
    }];

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, KBReload,
                                    (__bridge CFStringRef)KBReloadNote, NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
}
