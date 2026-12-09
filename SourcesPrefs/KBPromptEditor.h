#import <UIKit/UIKit.h>

/// Edits one 常用语 group: a name and one phrase per line.
@interface KBPromptEditorController : UIViewController
@property (nonatomic, assign) NSInteger groupIndex;
@property (nonatomic, copy) void (^onSaved)(void);
- (instancetype)initWithGroup:(NSInteger)index;
@end
