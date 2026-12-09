#import "KBDock.h"
#import "KBDockBar.h"
#import "KBButtons.h"
#import <os/log.h>
#import <substrate.h>

static os_log_t KBLog(void) {
    static os_log_t log; static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create(KBDomain.UTF8String, "tweak"); });
    return log;
}

static void *kBarKey;
static void *kFingerprintKey;
static __weak UIView *gActiveHost;
static BOOL gKeyboardVisible;
static void *kAppliedKey;
static NSString *gFingerprint;

static NSString *KBFingerprint(KBStyle s) {
    NSArray<NSArray<NSString *> *> *rows = KBActionRows();
    return [@[@(s.btnW), @(s.btnH), @(s.rows), @(s.radius), @(s.iconSize), @(s.fontSize),
             @(s.bold), @(s.hideGlobeMic), @(s.useIcons), @(s.enabled),
             s.bgColor.description ?: @"-", s.borderColor.description ?: @"-",
             s.textColor.description ?: @"-", [rows componentsJoinedByString:@"/"]]
        componentsJoinedByString:@"|"];
}

static CGFloat KBStripHeight(UIView *host, UIView **outRemote) {
    CGFloat remoteH = 0;
    UIView *remote = nil;
    UIView *dock = nil;
    for (UIView *s in host.subviews) {
        NSString *cn = NSStringFromClass([s class]);
        if ([cn isEqualToString:@"UIKeyboardDockView"]) {
            dock = s;
            continue;
        }
        if ([cn containsString:@"DockBar"]) continue;
        if (s.frame.size.height >= remoteH) {
            remoteH = s.frame.size.height;
            remote = s;
        }
    }
    if (remote == nil && dock != nil) remoteH = host.bounds.size.height - 0;
    if (outRemote) *outRemote = remote;
    return host.bounds.size.height - remoteH;
}

static void KBHideDockItems(UIView *host, BOOL hideDictation) {
    for (UIView *s in host.subviews) {
        if (![NSStringFromClass([s class]) isEqualToString:@"UIKeyboardDockView"]) continue;
        NSMutableArray<UIView *> *items = [NSMutableArray array];
        for (UIView *item in s.subviews) {
            if ([NSStringFromClass([item class]) containsString:@"DockItem"]) [items addObject:item];
        }
        for (NSUInteger i = 0; i < items.count; i++) {
            // The last dock item is the dictation (mic) button.
            if (i == items.count - 1 && !hideDictation) continue;
            items[i].hidden = YES;
            items[i].alpha = 0.0;
        }
    }
}

static void KBRemoveBar(UIView *host) {
    KBDockBar *bar = objc_getAssociatedObject(host, &kBarKey);
    if (bar) {
        [bar removeFromSuperview];
        objc_setAssociatedObject(host, &kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(host, &kFingerprintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void KBInstallInHost(UIView *host) {
    if (host == nil || ![host isKindOfClass:[UIView class]]) return;
    CGFloat hostH = host.bounds.size.height;
    if (hostH < 40 || host.window == nil || host.window.hidden) {
        KBRemoveBar(host);
        return;
    }

    BOOL dark = (host.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    KBStyle style = KBSettingsLoadForDark(dark);
    if (style.offsetX > 100) style.offsetX = 100;
    if (style.offsetX < -100) style.offsetX = -100;
    KBDockBar *bar = objc_getAssociatedObject(host, &kBarKey);

    if (!style.enabled || KBInExcludedApp()) {
        if (bar) { [bar removeFromSuperview]; objc_setAssociatedObject(host, &kBarKey, nil, OBJC_ASSOCIATION_RETAIN); }
        return;
    }
    KBHistorySync();

    int rows = (int)KBButtonRowCount();
    CGFloat needed = KBBarNeededHeight(style, dark);
    UIView *remote = nil;
    CGFloat strip = KBStripHeight(host, &remote);
    if (remote == nil) {
        static NSTimeInterval lastNoRemote;
        NSTimeInterval now = [NSDate date].timeIntervalSince1970;
        if (now - lastNoRemote > 3) {
            lastNoRemote = now;
            os_log(KBLog(), "skip no remote host=%.0f subs=%lu prog=%{public}s", hostH,
                   (unsigned long)host.subviews.count, getprogname());
        }
        return;
    }
    CGFloat screenH = host.window.bounds.size.height;
    CGFloat remoteH = remote.bounds.size.height;
    BOOL tooTall = (screenH > 1 && hostH > screenH * 0.72);
    BOOL remoteVisible = (remote.window != nil);
    static NSTimeInterval lastDiag;
    NSTimeInterval nowDiag = [NSDate date].timeIntervalSince1970;
    if (nowDiag - lastDiag > 1.0) {
        lastDiag = nowDiag;
        os_log(KBLog(), "diag hostY=%.0f hostH=%.0f remoteH=%.0f rHid=%d rA=%.2f vis=%d screen=%.0f prog=%{public}s",
               host.frame.origin.y, hostH, remoteH, (int)remote.hidden, remote.alpha,
               (int)gKeyboardVisible, screenH, getprogname());
    }
    if (hostH < 100 || !remoteVisible || !gKeyboardVisible || remoteH < 80 || tooTall || host.alpha < 0.05 || host.hidden) {
        KBDockBar *hidden = objc_getAssociatedObject(host, &kBarKey);
        hidden.alpha = 0;
        return;
    }
    if (tooTall) {
        static NSTimeInterval lastLog;
        NSTimeInterval now = [NSDate date].timeIntervalSince1970;
        if (now - lastLog > 3) {
            lastLog = now;
            os_log(KBLog(), "skip too tall host=%.0f screen=%.0f prog=%{public}s", hostH, screenH,
                   getprogname());
        }
        return;
    }

    if (gActiveHost != nil && gActiveHost != host) {
        KBDockBar *old = objc_getAssociatedObject(gActiveHost, &kBarKey);
        if (old) {
            [old removeFromSuperview];
            objc_setAssociatedObject(gActiveHost, &kBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    gActiveHost = host;

    if (strip < needed) {
        CGFloat applied = [objc_getAssociatedObject(host, &kAppliedKey) doubleValue];
        CGFloat naturalStrip = strip - applied;
        CGFloat delta = needed - MAX(naturalStrip, 0);
        CGFloat shift = delta - applied;
        CGRect f = host.frame;
        f.origin.y -= shift;
        f.size.height += shift;
        host.frame = f;
        objc_setAssociatedObject(host, &kAppliedKey, @(delta), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        for (UIView *s in host.subviews) {
            NSString *cn = NSStringFromClass([s class]);
            if ([cn isEqualToString:@"UIKeyboardDockView"]) {
                s.frame = host.bounds;
            }
        }
        strip = needed;
    }

    NSString *fp = KBFingerprint(style);
    BOOL rebuild = (bar == nil) || ![fp isEqualToString:objc_getAssociatedObject(host, &kFingerprintKey) ?: @""];

    UIView *container = host.superview ?: host;
    if (bar == nil) {
        bar = [[KBDockBar alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(host, &kBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (bar.superview != container) [bar removeFromSuperview], [container addSubview:bar];
    CGFloat w = host.bounds.size.width;
    CGFloat containerH = host.window.bounds.size.height > 1 ? host.window.bounds.size.height : container.bounds.size.height;
    CGFloat y = host.frame.origin.y + host.bounds.size.height - needed + style.offsetY;
    if (y + needed > containerH) y = containerH - needed;
    if (y + needed > screenH) y = screenH - needed;
    if (y < 0) y = 0;
    bar.frame = CGRectMake(host.frame.origin.x, y, w, needed);
    if (rebuild) {
        [bar reloadWithStyle:style dark:dark];
        objc_setAssociatedObject(host, &kFingerprintKey, fp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        os_log(KBLog(), "bar built rows=%d needed=%.0f hostY=%.0f hostH=%.0f hostW=%.0f barY=%.0f barW=%.0f prog=%{public}s",
               rows, needed, host.frame.origin.y, hostH, host.frame.size.width, bar.frame.origin.y,
               bar.frame.size.width, getprogname());
    }
    bar.alpha = 1;
    [container bringSubviewToFront:bar];
    if (style.hideGlobeMic) KBHideDockItems(host, style.hideDictation);
}

static void (*OrigHostLayout)(id, SEL);
static void HookedHostLayout(id self, SEL _cmd) {
    if (OrigHostLayout) OrigHostLayout(self, _cmd);
    @try {
        KBInstallInHost((UIView *)self);
    } @catch (NSException *e) {
        os_log(KBLog(), "layout exception %{public}s", e.reason.UTF8String);
    }
}

static void KBCollectHosts(UIView *view, NSMutableArray<UIView *> *out);

static void KBRefreshHosts(void) {
    NSMutableArray<UIView *> *hosts = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) KBCollectHosts(w, hosts);
    }
    for (UIView *v in hosts) {
        objc_setAssociatedObject(v, &kFingerprintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        KBInstallInHost(v);
    }
}

static void KBReload(CFNotificationCenterRef center, void *observer, CFStringRef name,
                     const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSMutableArray<UIView *> *hosts = [NSMutableArray array];
        for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
            if (![sc isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                for (UIView *v in w.subviews) {
                    if ([v isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) [hosts addObject:v];
                }
            }
        }
        for (UIView *h in hosts) {
            objc_setAssociatedObject(h, &kFingerprintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [h setNeedsLayout];
            KBInstallInHost(h);
        }
    });
}

__attribute__((constructor)) static void TweakInitialize(void) {
    os_log(KBLog(), "ApelinLoaded %{public}s in %{public}s", APELIN_BUILD_ID, getprogname());

    Class hostClass = objc_getClass("UIInputSetHostView");
    if (hostClass == Nil) return;

    MSHookMessageEx(hostClass, @selector(layoutSubviews), (IMP)HookedHostLayout, (IMP *)&OrigHostLayout);

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIKeyboardWillShowNotification object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) {
                    gKeyboardVisible = YES;
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{ KBRefreshHosts(); });
                }];
    [nc addObserverForName:UIKeyboardDidShowNotification object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) {
                    gKeyboardVisible = YES;
                    KBRefreshHosts();
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                                   dispatch_get_main_queue(), ^{ KBRefreshHosts(); });
                }];
    [nc addObserverForName:UIKeyboardWillHideNotification object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) { gKeyboardVisible = NO; KBRefreshHosts(); }];
    [nc addObserverForName:UIKeyboardDidHideNotification object:nil queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *n) {
                    gKeyboardVisible = NO;
                    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
                        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
                        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
                            for (UIView *v in w.subviews) {
                                if ([v isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) KBRemoveBar(v);
                            }
                        }
                    }
                }];

    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, KBReload,
                                    (__bridge CFStringRef)KBReloadNote, NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
}

static void KBCollectHosts(UIView *view, NSMutableArray<UIView *> *out) {
    if ([view isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) [out addObject:view];
    for (UIView *s in view.subviews) KBCollectHosts(s, out);
}
