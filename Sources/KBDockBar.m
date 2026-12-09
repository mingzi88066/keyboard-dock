#import "KBDockBar.h"
#import "KBButtons.h"
#import <objc/runtime.h>
#import <os/log.h>

BOOL KBIsOurView(UIView *view) {
    return [view isKindOfClass:[KBDockBar class]];
}

static const CGFloat kGap = 4.0;
static const CGFloat kPad = 3.0;
static void *kActionKey;

@interface KBDockBar ()
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@end

@implementation KBDockBar

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        _buttons = [NSMutableArray array];
    }
    return self;
}

- (void)reloadWithStyle:(KBStyle)style dark:(BOOL)dark {
    for (UIView *v in self.subviews) [v removeFromSuperview];
    [self.buttons removeAllObjects];

    NSArray<KBButton *> *all = KBButtons();
    NSInteger rowCount = KBButtonRowCount();
    self.rowsUsed = (int)rowCount;
    self.neededHeight = KBBarNeededHeight(style, dark);

    CGFloat w = self.bounds.size.width;
    if (w <= 0) w = [UIScreen mainScreen].bounds.size.width;
    CGFloat inset = MAX(-40.0, MIN(40.0, style.offsetX));
    CGFloat rowW = MAX(120.0, w - inset * 2);

    CGFloat y = kPad;
    for (NSInteger r = 0; r < rowCount; r++) {
        CGFloat rowH = KBButtonRowHeight(style, dark, r);
        UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, y, w, rowH)];
        scroll.contentInset = UIEdgeInsetsMake(0, inset, 0, inset);
        scroll.showsHorizontalScrollIndicator = NO;
        scroll.alwaysBounceHorizontal = YES;
        scroll.backgroundColor = [UIColor clearColor];

        UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectMake(0, 0, w - inset * 2, rowH)];
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.spacing = kGap;
        stack.alignment = UIStackViewAlignmentFill;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [scroll addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
            [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
            [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
            [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
            [stack.widthAnchor constraintGreaterThanOrEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        ]];

        NSInteger end = MIN((r + 1) * 5, (NSInteger)all.count);
        for (NSInteger i = r * 5; i < end; i++) {
            KBButton *item = all[(NSUInteger)i];
            KBStyle st = KBButtonStyle(item, style, dark);
            UIButton *b = [self buttonForItem:item style:st];
            b.translatesAutoresizingMaskIntoConstraints = NO;
            [stack addArrangedSubview:b];
            [b.widthAnchor constraintEqualToConstant:MAX(24.0, st.btnW)].active = YES;
            [self.buttons addObject:b];
        }
        UIView *spacer = [[UIView alloc] init];
        spacer.translatesAutoresizingMaskIntoConstraints = NO;
        spacer.userInteractionEnabled = NO;
        [spacer setContentHuggingPriority:1 forAxis:UILayoutConstraintAxisHorizontal];
        [stack addArrangedSubview:spacer];

        [self addSubview:scroll];
        y += rowH + kGap;
    }
    self.accessibilityIdentifier = @"kbdock.bar";
}

- (UIButton *)buttonForItem:(KBButton *)item style:(KBStyle)style {
    NSString *action = [item resolvedAction];
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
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
    UIColor *textColor = style.textColor ?: [UIColor darkTextColor];
    [b setTitleColor:textColor forState:UIControlStateNormal];

    NSString *title = item.title.length ? item.title : KBActionTitle(action);
    [b setTitle:title forState:UIControlStateNormal];

    if ([item.iconType isEqualToString:@"sym"] && item.icon.length &&
        [UIImage systemImageNamed:item.icon]) {
        UIImageSymbolConfiguration *cfg =
            [UIImageSymbolConfiguration configurationWithPointSize:style.iconSize
                                                            weight:style.bold ? UIImageSymbolWeightSemibold
                                                                              : UIImageSymbolWeightRegular];
        [b setImage:[[UIImage systemImageNamed:item.icon] imageByApplyingSymbolConfiguration:cfg]
           forState:UIControlStateNormal];
        b.tintColor = textColor;
    }
    objc_setAssociatedObject(b, &kActionKey, action, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)buttonTapped:(UIButton *)sender {
    NSString *action = objc_getAssociatedObject(sender, &kActionKey);
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    KBActionPerform(action);
}

@end
