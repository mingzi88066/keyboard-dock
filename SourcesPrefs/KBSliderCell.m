#import "KBSliderCell.h"

@implementation KBSliderCell

+ (instancetype)cellWithTitle:(NSString *)title {
    KBSliderCell *cell = [[KBSliderCell alloc] initWithStyle:UITableViewCellStyleDefault
                                             reuseIdentifier:nil];
    cell.titleLabel.text = title;
    return cell;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if ((self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont systemFontOfSize:16];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_titleLabel];

        _valueLabel = [[UILabel alloc] init];
        _valueLabel.font = [UIFont systemFontOfSize:12];
        _valueLabel.textAlignment = NSTextAlignmentCenter;
        _valueLabel.userInteractionEnabled = NO;
        _valueLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_valueLabel];

        _minusButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_minusButton setTitle:@"-" forState:UIControlStateNormal];
        _minusButton.titleLabel.font = [UIFont systemFontOfSize:20];
        _minusButton.backgroundColor = [UIColor tertiarySystemFillColor];
        _minusButton.layer.cornerRadius = 8;
        _minusButton.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_minusButton];

        _plusButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_plusButton setTitle:@"+" forState:UIControlStateNormal];
        _plusButton.titleLabel.font = [UIFont systemFontOfSize:20];
        _plusButton.backgroundColor = [UIColor tertiarySystemFillColor];
        _plusButton.layer.cornerRadius = 8;
        _plusButton.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_plusButton];

        _slider = [[UISlider alloc] init];
        _slider.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_slider];

        UILayoutGuide *g = self.contentView.layoutMarginsGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_titleLabel.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
            [_titleLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],

            [_valueLabel.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [_valueLabel.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:6],
            [_valueLabel.widthAnchor constraintEqualToConstant:90],

            [_minusButton.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
            [_minusButton.topAnchor constraintEqualToAnchor:_titleLabel.bottomAnchor constant:8],
            [_minusButton.widthAnchor constraintEqualToConstant:32],
            [_minusButton.heightAnchor constraintEqualToConstant:30],
            [_minusButton.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],

            [_plusButton.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],
            [_plusButton.centerYAnchor constraintEqualToAnchor:_minusButton.centerYAnchor],
            [_plusButton.widthAnchor constraintEqualToConstant:32],
            [_plusButton.heightAnchor constraintEqualToConstant:30],

            [_slider.leadingAnchor constraintEqualToAnchor:_minusButton.trailingAnchor constant:10],
            [_slider.trailingAnchor constraintEqualToAnchor:_plusButton.leadingAnchor constant:-10],
            [_slider.centerYAnchor constraintEqualToAnchor:_minusButton.centerYAnchor],
        ]];
    }
    return self;
}

@end
