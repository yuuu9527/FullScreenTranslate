#import "YuFullScreenTranslatePicker.h"
#import "YuFullScreenTranslateGlass.h"
#import <QuartzCore/QuartzCore.h>

@implementation YuFullScreenTranslatePicker {
    UIImage *_still;
    YuFullScreenTranslateSelection _selection;
    UIView *_bar;
    UIButton *_lens, *_translate;
    UIView *_divider;
    CAGradientLayer *_veil;
}

- (instancetype)initWithImage:(UIImage *)image selection:(YuFullScreenTranslateSelection)selection {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _still = image;
        _selection = [selection copy];
    }
    return self;
}

- (UIButton *)yu_fullscreentranslate_button:(NSString *)title symbol:(NSString *)symbol {
    UIButtonConfiguration *c = UIButtonConfiguration.plainButtonConfiguration;
    c.image = [UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightMedium]];
    c.imagePadding = 8;
    c.contentInsets = NSDirectionalEdgeInsetsZero;
    c.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:
        @{NSFontAttributeName:[UIFont systemFontOfSize:16 weight:UIFontWeightMedium]}];
    c.baseForegroundColor = UIColor.whiteColor;
    c.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.configuration = c;
    button.exclusiveTouch = YES;
    [button addTarget:self action:@selector(yu_fullscreentranslate_select:) forControlEvents:UIControlEventTouchUpInside];
    [_bar addSubview:button];
    return button;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.view.accessibilityViewIsModal = YES;
    UIImageView *still = [[UIImageView alloc] initWithImage:_still];
    still.frame = self.view.bounds;
    still.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:still];
    _veil = [CAGradientLayer layer];
    _veil.colors = @[(id)[UIColor colorWithWhite:0 alpha:.024].CGColor,
                     (id)[UIColor colorWithWhite:0 alpha:.055].CGColor,
                     (id)[UIColor colorWithWhite:0 alpha:.16].CGColor];
    _veil.locations = @[@.38,@.76,@1];
    [still.layer addSublayer:_veil];
    UIButton *cancel = [UIButton buttonWithType:UIButtonTypeCustom];
    cancel.frame = self.view.bounds;
    cancel.autoresizingMask = still.autoresizingMask;
    cancel.accessibilityLabel = @"取消选择";
    [cancel addTarget:self action:@selector(yu_fullscreentranslate_select:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:cancel];
    _bar = [UIView new];
    _bar.layer.cornerRadius = 27.5;
    _bar.layer.shadowRadius = 12;
    _bar.layer.shadowOffset = CGSizeMake(0,5);
    _bar.layer.shadowOpacity = .31;
    [self.view addSubview:_bar];
    YuFullScreenTranslateGlass *plate = [[YuFullScreenTranslateGlass alloc] initWithImage:_still];
    plate.frame = _bar.bounds;
    plate.autoresizingMask = still.autoresizingMask;
    [_bar addSubview:plate];
    _lens = [self yu_fullscreentranslate_button:@"放大镜" symbol:@"plus.magnifyingglass"];
    NSString *textSymbol = [UIImage systemImageNamed:@"translate"] ? @"translate" : @"character.book.closed";
    _translate = [self yu_fullscreentranslate_button:@"全屏翻译" symbol:textSymbol];
    _divider = [UIView new];
    _divider.backgroundColor = [UIColor colorWithWhite:1 alpha:.32];
    _divider.userInteractionEnabled = NO;
    [_bar addSubview:_divider];
    self.view.accessibilityElements = @[_lens, _translate, cancel];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    _veil.frame = bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat w = MIN(274, MAX(0, CGRectGetWidth(bounds)-safe.left-safe.right-16));
    CGFloat bottom = MAX(12, safe.bottom + 3);
    _bar.bounds = CGRectMake(0, 0, w, 55);
    _bar.center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMaxY(bounds)-bottom-27.5);
    CGFloat cut = round(w * 129.5 / 274.0);
    _lens.frame = CGRectMake(0, 0, cut, 55);
    _translate.frame = CGRectMake(cut, 0, w-cut, 55);
    _divider.frame = CGRectMake(cut-.35,16.5,.7,22);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    _bar.transform = CGAffineTransformMake(.7, 0, 0, .76, 0, 30);
    _bar.alpha = 0;
    [UIView animateWithDuration:.39 delay:0 usingSpringWithDamping:.84 initialSpringVelocity:.6
        options:UIViewAnimationOptionAllowUserInteraction animations:^{
            self->_bar.transform = CGAffineTransformIdentity;
            self->_bar.alpha = 1;
        } completion:nil];
}

- (void)yu_fullscreentranslate_select:(UIButton *)sender {
    YuFullScreenTranslateSelection action = _selection;
    _selection = nil;
    if (action) action(sender == _lens ? YuFullScreenTranslateChoiceLens :
                       sender == _translate ? YuFullScreenTranslateChoiceTranslate : YuFullScreenTranslateChoiceCancel);
}
- (BOOL)accessibilityPerformEscape { [self yu_fullscreentranslate_select:nil]; return YES; }
- (BOOL)prefersStatusBarHidden { return YES; }
@end
