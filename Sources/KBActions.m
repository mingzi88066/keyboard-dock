#import "KBDock.h"
#import <objc/message.h>
#import <os/log.h>

static os_log_t KBLog(void) {
    static os_log_t log; static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create(KBDomain.UTF8String, "tweak"); });
    return log;
}

static UIResponder *KBFindIn(UIView *v) {
    if (v.isFirstResponder) return v;
    for (UIView *s in v.subviews) {
        UIResponder *r = KBFindIn(s);
        if (r) return r;
    }
    return nil;
}

static __weak UIResponder *gLastResponder;

void KBNoteFocus(void) {
    UIResponder *r = nil;
    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]]) [wins addObjectsFromArray:((UIWindowScene *)sc).windows];
    }
    for (UIWindow *w in wins) {
        UIResponder *found = KBFindIn(w);
        if (found) { r = found; break; }
    }
    if (r) gLastResponder = r;
}

static UIResponder *KBCurrentInput(void) {
    NSMutableArray<UIWindow *> *wins = [NSMutableArray array];
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]]) {
            [wins addObjectsFromArray:((UIWindowScene *)sc).windows];
        }
    }
    UIResponder *fallback = nil;
    for (UIWindow *w in wins) {
        UIResponder *r = KBFindIn(w);
        if (r == nil) continue;
        if ([r conformsToProtocol:@protocol(UITextInput)]) return r;
        if (fallback == nil) fallback = r;
    }
    if (fallback == nil) return gLastResponder;
    return fallback;
}

static UIResponder<UITextInput> *KBTextInput(void) {
    UIResponder *r = KBCurrentInput();
    if ([r conformsToProtocol:@protocol(UITextInput)]) return (UIResponder<UITextInput> *)r;
    return nil;
}

static void KBSend(NSString *sel, UIResponder *target) {
    SEL s = NSSelectorFromString(sel);
    if (target && [target respondsToSelector:s]) {
        ((void (*)(id, SEL, id))objc_msgSend)(target, s, nil);
        return;
    }
    [[UIApplication sharedApplication] sendAction:s to:nil from:nil forEvent:nil];
}

static void KBMoveCursor(int delta) {
    id<UITextInput> input = KBTextInput();
    if (input == nil) return;
    UITextRange *sel = input.selectedTextRange;
    if (sel == nil) return;
    UITextPosition *p = delta < 0 ? [input positionFromPosition:sel.start offset:delta]
                                  : [input positionFromPosition:sel.end offset:delta];
    if (p == nil) return;
    UITextRange *r = [input textRangeFromPosition:p toPosition:p];
    if (r) input.selectedTextRange = r;
}

void KBActionPerform(NSString *action) {
    if (action.length == 0) return;
    KBNoteFocus();
    if ([action isEqualToString:@"history"]) {
        KBPresentList(@"剪贴板历史", KBHistory(), ^(NSString *s) { KBInsertText(s); });
        return;
    }
    if ([action hasPrefix:@"textgroup"]) {
        int idx = [[action substringFromIndex:9] intValue];
        NSArray<NSString *> *items = KBPhraseGroup(idx);
        KBPresentList(KBPhraseGroupName(idx) ?: [NSString stringWithFormat:@"常用语%d", idx], items,
                      ^(NSString *s) { KBInsertText(s); });
        return;
    }
    UIResponder *resp = KBCurrentInput();
    if (resp == nil) {
        os_log(KBLog(), "action %{public}s: no responder", action.UTF8String);
        return;
    }
    if ([action isEqualToString:@"selectall"] || [action isEqualToString:@"mark"]) {
        KBSend(@"selectAll:", resp);
    } else if ([action isEqualToString:@"copy"]) {
        KBSend(@"copy:", resp);
    } else if ([action isEqualToString:@"cut"]) {
        KBSend(@"cut:", resp);
    } else if ([action isEqualToString:@"paste"]) {
        KBSend(@"paste:", resp);
    } else if ([action isEqualToString:@"delete"]) {
        KBSend(@"deleteBackward", resp);
    } else if ([action isEqualToString:@"clear"]) {
        id<UITextInput> input = KBTextInput();
        UITextRange *all = [input textRangeFromPosition:input.beginningOfDocument
                                             toPosition:input.endOfDocument];
        if (all) {
            input.selectedTextRange = all;
            [input deleteBackward];
            UITextRange *caret = [input textRangeFromPosition:input.beginningOfDocument
                                                   toPosition:input.beginningOfDocument];
            if (caret) input.selectedTextRange = caret;
        }
    } else if ([action isEqualToString:@"closekbd"]) {
        [resp resignFirstResponder];
    } else if ([action isEqualToString:@"undo"]) {
        [[resp undoManager] undo];
    } else if ([action isEqualToString:@"redo"]) {
        [[resp undoManager] redo];
    } else if ([action isEqualToString:@"cursorleft"]) {
        KBMoveCursor(-1);
    } else if ([action isEqualToString:@"cursorright"]) {
        KBMoveCursor(1);
    } else if ([action isEqualToString:@"inputmode"]) {
        KBSend(@"advanceToNextInputMode", nil);
        KBSend(@"handleInputModeListFromEdge:withGesture:", nil);
    } else if ([action isEqualToString:@"dictate"]) {
        Class dict = objc_getClass("UIDictationController");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        id ctl = (dict && [dict respondsToSelector:shared]) ? ((id (*)(id, SEL))objc_msgSend)(dict, shared) : nil;
        if (ctl && [ctl respondsToSelector:NSSelectorFromString(@"startDictation")]) {
            ((void (*)(id, SEL))objc_msgSend)(ctl, NSSelectorFromString(@"startDictation"));
        } else {
            KBSend(@"startDictation", nil);
        }
    } else if ([action isEqualToString:@"newline"]) {
        id<UITextInput> input = KBTextInput();
        if (input) [input insertText:@"\n"];
        else KBSend(@"insertNewline:", resp);
    } else if ([action isEqualToString:@"textstart"] || [action isEqualToString:@"textend"]) {
        id<UITextInput> input = KBTextInput();
        UITextPosition *p = [action isEqualToString:@"textstart"] ? input.beginningOfDocument
                                                                  : input.endOfDocument;
        UITextRange *r = p ? [input textRangeFromPosition:p toPosition:p] : nil;
        if (r) input.selectedTextRange = r;
    }
    os_log(KBLog(), "action %{public}s done", action.UTF8String);
}

void KBInsertText(NSString *text) {
    if (text.length == 0) return;
    [gLastResponder becomeFirstResponder];
    id<UITextInput> input = KBTextInput();
    if (input == nil && [gLastResponder conformsToProtocol:@protocol(UITextInput)]) {
        [(UIResponder<UITextInput> *)gLastResponder insertText:text];
        return;
    }
    if (input) {
        [input insertText:text];
        return;
    }
    UIResponder *r = KBCurrentInput();
    if (r) KBSend(@"insertText:", r);
}

BOOL KBHasFocusedInput(void) {
    return KBCurrentInput() != nil;
}
