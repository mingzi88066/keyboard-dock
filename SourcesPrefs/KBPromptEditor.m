#import "KBPromptEditor.h"

static NSString *const kDom = @"com.apelin.keyboarddock";

static id KBPGet(NSString *key) {
    return (__bridge_transfer id)CFPreferencesCopyValue((__bridge CFStringRef)key,
                                                        (__bridge CFStringRef)kDom,
                                                        kCFPreferencesCurrentUser,
                                                        kCFPreferencesAnyHost);
}

static void KBPSet(NSString *key, id value) {
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value,
                          (__bridge CFStringRef)kDom, kCFPreferencesCurrentUser,
                          kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)kDom, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         CFSTR("com.apelin.keyboarddock/reload"), NULL, NULL, true);
}

@implementation KBPromptEditorController {
    UITextField *_nameField;
    UITextView *_textView;
}

- (instancetype)initWithGroup:(NSInteger)index {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _groupIndex = index;
        self.title = [NSString stringWithFormat:@"常用语第 %ld 组", (long)index];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    _nameField = [[UITextField alloc] initWithFrame:CGRectMake(16, 16, self.view.bounds.size.width - 32, 40)];
    _nameField.borderStyle = UITextBorderStyleRoundedRect;
    _nameField.placeholder = @"分组名称（显示在按钮上）";
    _nameField.text = KBPGet([NSString stringWithFormat:@"pg%ldn", (long)_groupIndex]);
    _nameField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:_nameField];

    UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(16, 62, self.view.bounds.size.width - 32, 16)];
    hint.text = @"每行一条常用语；点 Dock 栏按钮后从列表插入。";
    hint.font = [UIFont systemFontOfSize:12];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:hint];

    _textView = [[UITextView alloc] initWithFrame:CGRectMake(16, 86, self.view.bounds.size.width - 32,
                                                             self.view.bounds.size.height - 120)];
    _textView.font = [UIFont systemFontOfSize:15];
    _textView.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    _textView.layer.cornerRadius = 10;
    _textView.text = KBPGet([NSString stringWithFormat:@"pg%ldt", (long)_groupIndex]) ?: @"";
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_textView];

    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone
                                        target:self action:@selector(save)];
}

- (void)save {
    NSString *name = [_nameField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    KBPSet([NSString stringWithFormat:@"pg%ldn", (long)_groupIndex], name.length ? name : @"");
    KBPSet([NSString stringWithFormat:@"pg%ldt", (long)_groupIndex], _textView.text ?: @"");
    if (self.onSaved) self.onSaved();
    [self.navigationController popViewControllerAnimated:YES];
}

@end
