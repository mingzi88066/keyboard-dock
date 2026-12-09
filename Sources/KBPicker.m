#import "KBDock.h"
#import <objc/runtime.h>

/// A floating list above the keyboard; picking a row calls `onPick` and closes.
@interface KBPickerWindow : UIWindow <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy) NSArray<NSString *> *items;
@property (nonatomic, copy) void (^onPick)(NSString *);
@property (nonatomic, strong) UITableView *table;
@end

static KBPickerWindow *gPicker;

static UIWindowScene *KBPickerScene(void) {
    UIWindow *key = nil;
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)sc;
        for (UIWindow *w in ws.windows) {
            if (w.isKeyWindow) key = w;
        }
        if (key) return ws;
    }
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if ([sc isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)sc;
    }
    return nil;
}

@interface KBPickerRootController : UIViewController
@end

@implementation KBPickerRootController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
}
@end

@implementation KBPickerWindow

- (BOOL)canBecomeKeyWindow { return NO; }


- (instancetype)initWithTitle:(NSString *)title items:(NSArray<NSString *> *)items {
    UIWindowScene *scene = KBPickerScene();
    if (scene == nil) return nil;
    if ((self = [super initWithWindowScene:scene])) {
        _items = [items copy];
        self.windowLevel = UIWindowLevelAlert + 1000;
        self.backgroundColor = [UIColor clearColor];
        self.frame = scene.coordinateSpace.bounds;

        KBPickerRootController *root = [[KBPickerRootController alloc] init];
        self.rootViewController = root;

        UIControl *dim = [[UIControl alloc] initWithFrame:self.bounds];
        dim.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.18];
        [dim addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [root.view addSubview:dim];

        CGFloat h = MIN(360.0, 60.0 + items.count * 44.0);
        UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(8, self.bounds.size.height - h - 8,
                                                                 self.bounds.size.width - 16, h)];
        panel.backgroundColor = [UIColor secondarySystemBackgroundColor];
        panel.layer.cornerRadius = 14;
        panel.layer.cornerCurve = kCACornerCurveContinuous;
        panel.clipsToBounds = YES;
        panel.autoresizingMask = UIViewAutoresizingFlexibleTopMargin;
        [root.view addSubview:panel];

        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, panel.bounds.size.width - 80, 44)];
        label.text = title;
        label.font = [UIFont boldSystemFontOfSize:16];
        [panel addSubview:label];

        UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
        close.frame = CGRectMake(panel.bounds.size.width - 70, 0, 60, 44);
        [close setTitle:@"关闭" forState:UIControlStateNormal];
        [close addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:close];

        _table = [[UITableView alloc] initWithFrame:CGRectMake(0, 44, panel.bounds.size.width,
                                                               h - 44)
                                              style:UITableViewStylePlain];
        _table.dataSource = self;
        _table.delegate = self;
        _table.rowHeight = 44;
        _table.backgroundColor = [UIColor clearColor];
        [_table registerClass:[UITableViewCell class] forCellReuseIdentifier:@"c"];
        [panel addSubview:_table];

        if (items.count == 0) {
            UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(0, 44, panel.bounds.size.width, h - 44)];
            empty.text = @"（空）";
            empty.textAlignment = NSTextAlignmentCenter;
            empty.textColor = [UIColor secondaryLabelColor];
            [panel addSubview:empty];
        }
    }
    return self;
}

- (void)show {
    self.hidden = NO;
    gPicker = self;
}

- (void)close {
    self.hidden = YES;
    gPicker = nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *c = [tableView dequeueReusableCellWithIdentifier:@"c" forIndexPath:indexPath];
    NSString *s = self.items[(NSUInteger)indexPath.row];
    c.textLabel.text = [s stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    c.textLabel.numberOfLines = 1;
    c.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    c.backgroundColor = [UIColor clearColor];
    return c;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *s = self.items[(NSUInteger)indexPath.row];
    void (^cb)(NSString *) = self.onPick;
    [self close];
    if (cb) cb(s);
}

@end

void KBPresentList(NSString *title, NSArray<NSString *> *items, void (^onPick)(NSString *)) {
    if (gPicker) [gPicker close];
    KBPickerWindow *w = [[KBPickerWindow alloc] initWithTitle:title items:items];
    if (w == nil) return;
    w.onPick = onPick;
    [w show];
}
