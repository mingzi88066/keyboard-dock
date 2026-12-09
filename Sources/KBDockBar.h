#import "KBDock.h"

@interface KBDockBar : UIView
@property (nonatomic, assign) int rowsUsed;
@property (nonatomic, assign) CGFloat neededHeight;
- (void)reloadWithStyle:(KBStyle)style;
@end
