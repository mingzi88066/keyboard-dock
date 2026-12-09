#import "KBDockBar.h"
#import <os/log.h>
#import <objc/runtime.h>

BOOL KBIsOurView(UIView *view) {
    return [view isKindOfClass:[KBDockBar class]];
}

static const CGFloat kGap = 4.0;
static const CGFloat kPad = 3.0;

@interface KBDockBar ()
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@end

@implementation KBDockBar

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;
        _buttons = [NSMutableArray array];
    }
    return self;
}

- (void)reloadWithStyle:(KBStyle)style {
    for (UIView *v in self.subviews) [v removeFromSuperview];
    [self.buttons removeAllObjects];

    NSArray<NSArray<NSString *> *> *allRows = KBActionRows();
    NSMutableArray<NSArray<NSString *> *> *rows = [NSMutableArray array];
    for (NSArray<NSString *> *r in allRows) {
        if (r.count == 0) continue;
        [rows addObject:r];
        if ((int)rows.count >= style.rows) break;
    }
    int rowCount = (int)rows.count;
    if (rowCount < 1) rowCount = 1;

    self.rowsUsed = rowCount;
    self.neededHeight = kPad * 2 + rowCount * style.btnH + (rowCount - 1) * kGap;

    CGFloat w = self.bounds.size.width;
    if (w <= 0) w = [UIScreen mainScreen].bounds.size.width;

    CGFloat y = kPad;
    for (int i = 0; i < rowCount; i++) {
        NSArray<NSString *> *items = rows[i];
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, w, style.btnH)];
        scroll.showsHorizontalScrollIndicator = NO;
        scroll.showsVerticalScrollIndicator = NO;
        scroll.alwaysBounceHorizontal = YES;
        scroll.backgroundColor = [UIColor clearColor];

        UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectMake(0, 0, w, style.btnH)];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.spacing = kGap;
        stack.alignment = UIStackViewAlignmentCenter;
        stack.distribution = UIStackViewDistributionFill;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [scroll addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
            [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
            [stack.heightAnchor constraintEqualToAnchor:scroll.heightAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
            [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
            [stack.widthAnchor constraintGreaterThanOrEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        ]];

        for (NSString *action in items) {
            UIButton *b = [self buttonForAction:action style:style];
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [stack addArrangedSubview:b];
            [NSLayoutConstraint activateConstraints:@[
                [b.widthAnchor constraintEqualToConstant:MAX(24.0, style.btnW)],
                [b.heightAnchor constraintEqualToConstant:MAX(20.0, style.btnH)],
            ]];
            [self.buttons addObject:b];
        }
        UIView *spacer = [[UIView alloc] init];
        spacer.translatesAutoresizingMaskIntoConstraints = NO;
        spacer.userInteractionEnabled = NO;
        [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [stack addArrangedSubview:spacer];
        [self addSubview:scroll];
        y += style.btnH + kGap;
    }
    self.accessibilityIdentifier = @"kbdock.bar";
}

- (UIButton *)buttonForAction:(NSString *)action style:(KBStyle)style {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.tag = 0;
    b.layer.cornerRadius = style.radius;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 0.5;
    b.layer.borderColor = style.borderColor.CGColor;
    UIColor *bg = style.bgColor;
    if (bg == nil || CGColorGetAlpha(bg.CGColor) < 0.01) {
        bg = [UIColor colorWithWhite:1.0 alpha:0.92];
    }
    b.backgroundColor = bg;
    b.clipsToBounds = YES;
    b.titleLabel.font = style.bold ? [UIFont boldSystemFontOfSize:style.fontSize]
                                   : [UIFont systemFontOfSize:style.fontSize];
    [b setTitleColor:style.textColor ?: [UIColor darkTextColor] forState:UIControlStateNormal];
    NSString *title = KBActionTitle(action);
    [b setTitle:title forState:UIControlStateNormal];

    if (style.useIcons) {
        UIImage *img = [UIImage systemImageNamed:KBActionSymbol(action)];
        if (img) {
            UIImageSymbolConfiguration *cfg =
                [UIImageSymbolConfiguration configurationWithPointSize:style.iconSize
                                                                weight:style.bold ? UIImageSymbolWeightSemibold
                                                                                  : UIImageSymbolWeightRegular];
            [b setImage:[img imageByApplyingSymbolConfiguration:cfg] forState:UIControlStateNormal];
            b.tintColor = style.textColor ?: [UIColor darkTextColor];
        }
    }
    objc_setAssociatedObject(b, @selector(buttonForAction:style:), action,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)buttonTapped:(UIButton *)sender {
    NSString *action = objc_getAssociatedObject(sender, @selector(buttonForAction:style:));
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    KBActionPerform(action);
}

@end
