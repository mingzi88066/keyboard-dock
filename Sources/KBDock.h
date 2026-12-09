#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const KBDomain;
extern NSString *const KBReloadNote;

typedef struct {
    BOOL enabled;
    BOOL hideGlobeMic;
    BOOL hideDictation;
    int rows;
    double btnW, btnH, radius, iconSize, fontSize;
    double offsetX, offsetY;
    BOOL bold;
    UIColor *bgColor;
    UIColor *borderColor;
    UIColor *textColor;
    BOOL useIcons;
} KBStyle;

/// Settings snapshot, re-read on the reload notification.
KBStyle KBSettingsLoad(void);
BOOL KBSettingsMonitorClipboard(void);

/// Ordered action ids per row (NSArray<NSArray<NSString *> *>).
NSArray<NSArray<NSString *> *> *KBActionRows(void);
NSString *KBActionSymbol(NSString *action);
NSArray<NSString *> *KBActionIdentifiers(void);
NSArray<NSString *> *KBActionTitles(void);
NSString *KBActionDefaultForSlot(int r, int c);

/// Display title for an action id.
NSString *KBActionTitle(NSString *action);

/// Performs an action on the current text input.
void KBActionPerform(NSString *action);

/// Inserts text at the caret of the focused input.
void KBInsertText(NSString *text);
BOOL KBHasFocusedInput(void);
void KBNoteFocus(void);

/// Clipboard history (newest first) and phrases groups.
NSArray<NSString *> *KBHistory(void);
void KBHistoryClear(void);
void KBHistorySync(void);
NSString *KBPhraseGroupName(int idx);
NSArray<NSString *> *KBPhraseGroup(int idx);
NSArray<NSString *> *KBExcludedApps(void);
BOOL KBInExcludedApp(void);

/// Floating list above the keyboard; calls `onPick` with the chosen row.
KBStyle KBSettingsLoadForDark(BOOL dark);

void KBPresentList(NSString *title, NSArray<NSString *> *items, void (^onPick)(NSString *));

/// Shared bar view class name check.
BOOL KBIsOurView(UIView *view);

NS_ASSUME_NONNULL_END
