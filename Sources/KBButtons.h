#import "KBDock.h"

/// One dock button, as the original stores it.
@interface KBButton : NSObject
@property (nonatomic, copy) NSString *type;      // action | group
@property (nonatomic, copy) NSString *action;    // action id when type == action
@property (nonatomic, assign) NSInteger group;   // 1..10 when type == group
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *iconType;  // sym | none
@property (nonatomic, copy) NSString *icon;
@property (nonatomic, strong) NSDictionary *style; // w/h/radius/iconSize/alpha/bg/bd/fg/bold/font
+ (instancetype)fromDictionary:(NSDictionary *)d;
- (NSDictionary *)dictionary;
/// Action id the bar calls: an action id, "textgroupN", or nil for none.
- (NSString *)resolvedAction;
@end

NSArray<KBButton *> *KBButtons(void);
void KBSetButtons(NSArray<KBButton *> *buttons);
NSArray<KBButton *> *KBDefaultButtons(void);
/// Global style merged with this button's own values, for the given appearance.
KBStyle KBButtonStyle(KBButton *button, KBStyle base, BOOL dark);
/// Row of the button (5 per row) and its column.
NSInteger KBButtonMaxRows(void);
NSInteger KBButtonRowCount(void);
CGFloat KBButtonRowHeight(KBStyle base, BOOL dark, NSInteger row);
CGFloat KBBarNeededHeight(KBStyle base, BOOL dark);
