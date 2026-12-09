#import <UIKit/UIKit.h>

/// A settings row: title, value above the slider, "-" and "+" at its ends.
@interface KBSliderCell : UITableViewCell
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *valueLabel;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UIButton *minusButton;
@property (nonatomic, strong) UIButton *plusButton;
+ (instancetype)cellWithTitle:(NSString *)title;
@end
