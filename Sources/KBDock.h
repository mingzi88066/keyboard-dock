#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

extern NSString *const KBDomain;
extern NSString *const KBReloadNote;

typedef struct {
    BOOL enabled;
    BOOL hideGlobeMic;
    int rows;
    double btnW, btnH, radius, iconSize, fontSize;
    BOOL bold;
    UIColor *bgColor;
    UIColor *borderColor;
    UIColor *textColor;
    BOOL useIcons;
} KBStyle;

/// Settings snapshot, re-read on the reload notification.
KBStyle KBSettingsLoad(void);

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

/// Shared bar view class name check.
BOOL KBIsOurView(UIView *view);

NS_ASSUME_NONNULL_END
