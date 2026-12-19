#import "YuFullScreenTranslateOverlay.h"
#import "YuFullScreenTranslateContent.h"
#import <QuartzCore/QuartzCore.h>

// A public-API glass approximation, including on iOS versions before Liquid Glass.
@interface YuFullScreenTranslateToolbarShine : UIView
@end
@implementation YuFullScreenTranslateToolbarShine
+ (Class)layerClass { return CAGradientLayer.class; }
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        CAGradientLayer *shine = (CAGradientLayer *)self.layer;
        shine.colors = @[
            (__bridge id)[UIColor colorWithWhite:1 alpha:0.19].CGColor,
            (__bridge id)[UIColor colorWithWhite:1 alpha:0.035].CGColor,
            (__bridge id)[UIColor colorWithWhite:1 alpha:0].CGColor,
            (__bridge id)[UIColor colorWithWhite:1 alpha:0.07].CGColor
        ];
        shine.locations = @[@0, @0.35, @0.65, @1];
        shine.startPoint = CGPointMake(0.2, 0);
        shine.endPoint = CGPointMake(0.8, 1);
    }
    return self;
}
@end

@implementation YuFullScreenTranslateLine
@end

@interface YuFullScreenTranslateLineView : UIView
@property (nonatomic, strong) YuFullScreenTranslateLine *line;
@property (nonatomic, assign) BOOL showsTranslation;
@property (nonatomic, copy) void (^yu_fullscreentranslate_onToggle)(YuFullScreenTranslateLineView *view);
- (void)yu_fullscreentranslate_updateText;
- (void)yu_fullscreentranslate_setLine:(YuFullScreenTranslateLine *)line;
@end

@interface YuFullScreenTranslateOverlayWindow ()
@property (nonatomic, strong) UIImage *screenshot;
@property (nonatomic, strong) NSArray<YuFullScreenTranslateLine *> *lines;
@property (nonatomic, assign) BOOL showTranslationText;
@property (nonatomic, strong) UIImageView *screenshotView;
@property (nonatomic, strong) NSMutableArray<YuFullScreenTranslateLineView *> *lineViews;
@property (nonatomic, strong) UIViewController *hostController;
@property (nonatomic, strong) UIButton *translationToggleButton;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) UIView *translationLayer;
@end

static UIWindowScene *yu_fullscreentranslate_overlayScene(void) {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.screen != UIScreen.mainScreen) continue;
        if (windowScene.activationState == UISceneActivationStateForegroundActive) return windowScene;
        if (!fallback && windowScene.activationState == UISceneActivationStateForegroundInactive) fallback = windowScene;
    }
    return fallback;
}

@implementation YuFullScreenTranslateOverlayWindow

- (instancetype)yu_fullscreentranslate_configureWithScreenshot:(UIImage *)screenshot
                                                           lines:(NSArray<YuFullScreenTranslateLine *> *)lines {
    self.frame = [UIScreen mainScreen].bounds;
    self.windowLevel = UIWindowLevelStatusBar + 10;
    self.hidden = NO;
    self.backgroundColor = [UIColor clearColor];
    _screenshot = screenshot;
    _lines = lines ?: @[];
    _showTranslationText = YES;
    _lineViews = [NSMutableArray array];

    _hostController = [[UIViewController alloc] init];
    _hostController.view.frame = self.bounds;
    _hostController.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.rootViewController = _hostController;

    [self yu_fullscreentranslate_buildUI];
    return self;
}

+ (instancetype)yu_fullscreentranslate_overlayWithScreenshot:(UIImage *)screenshot
                                                       lines:(NSArray<YuFullScreenTranslateLine *> *)lines {
    UIWindowScene *scene = yu_fullscreentranslate_overlayScene();
    YuFullScreenTranslateOverlayWindow *window = scene
        ? [[self alloc] initWithWindowScene:scene]
        : [[self alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [window yu_fullscreentranslate_configureWithScreenshot:screenshot lines:lines];
    return window;
}

- (void)yu_fullscreentranslate_show {
    self.hidden = NO;
    [self makeKeyAndVisible];
}

- (void)yu_fullscreentranslate_dismiss {
    [self yu_fullscreentranslate_removeLineTargets];
    self.hidden = YES;
    self.rootViewController = nil;
    [self resignKeyWindow];
}

- (void)yu_fullscreentranslate_removeLineTargets {
    for (YuFullScreenTranslateLineView *v in _lineViews) {
        v.yu_fullscreentranslate_onToggle = nil;
    }
    [_lineViews removeAllObjects];
}

- (void)yu_fullscreentranslate_buildUI {
    UIView *root = _hostController.view;
    root.backgroundColor = [UIColor clearColor];

    _contentView = [[UIView alloc] initWithFrame:root.bounds];
    _contentView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [root addSubview:_contentView];

    [self yu_fullscreentranslate_buildInPlaceUI:_contentView];
    [self yu_fullscreentranslate_buildToolbar:_contentView];
}

- (void)yu_fullscreentranslate_buildInPlaceUI:(UIView *)root {
    CGRect bounds = root.bounds;

    _screenshotView = [[UIImageView alloc] initWithFrame:bounds];
    _screenshotView.image = _screenshot;
    _screenshotView.contentMode = UIViewContentModeScaleAspectFill;
    _screenshotView.userInteractionEnabled = YES;
    [root addSubview:_screenshotView];

    UIView *dim = [[UIView alloc] initWithFrame:bounds];
    // This layer owns dimming and translated blocks only. Hiding it reveals
    // the original screenshot, while the separate toolbar remains usable.
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.12];
    dim.userInteractionEnabled = YES;
    _translationLayer = dim;
    [root addSubview:dim];

    CGFloat screenW = bounds.size.width;
    CGFloat imgW = MAX(_screenshot.size.width, 1) * MAX(_screenshot.scale, 1);
    CGFloat imgH = MAX(_screenshot.size.height, 1) * MAX(_screenshot.scale, 1);

    for (YuFullScreenTranslateLine *line in _lines) {
        if (!yu_fullscreentranslate_shouldOverlayText(line.src, line.dst, line.translationAvailable)) continue;
        CGRect box = [self yu_fullscreentranslate_boundingBoxForLine:line imageWidth:imgW imageHeight:imgH screenWidth:screenW screenHeight:bounds.size.height];
        YuFullScreenTranslateLineView *view = [[YuFullScreenTranslateLineView alloc] initWithFrame:box];
        [view yu_fullscreentranslate_setLine:line];
        view.showsTranslation = _showTranslationText;
        [view yu_fullscreentranslate_updateText];
        view.yu_fullscreentranslate_onToggle = ^(YuFullScreenTranslateLineView *v) {
            v.showsTranslation = !v.showsTranslation;
            [v yu_fullscreentranslate_updateText];
        };
        [dim addSubview:view];
        [_lineViews addObject:view];
    }
    _translationLayer.hidden = !_showTranslationText || _lineViews.count == 0;
}

- (CGRect)yu_fullscreentranslate_boundingBoxForLine:(YuFullScreenTranslateLine *)line
                                             imageWidth:(CGFloat)imgW
                                            imageHeight:(CGFloat)imgH
                                            screenWidth:(CGFloat)screenW
                                           screenHeight:(CGFloat)screenH {
    CGFloat minX = CGFLOAT_MAX, minY = CGFLOAT_MAX, maxX = 0, maxY = 0;
    for (NSValue *value in line.points) {
        CGPoint p = [value CGPointValue];
        minX = MIN(minX, p.x);
        minY = MIN(minY, p.y);
        maxX = MAX(maxX, p.x);
        maxY = MAX(maxY, p.y);
    }
    if (minX == CGFLOAT_MAX) {
        return CGRectMake(screenW * 0.2, screenH * 0.4, screenW * 0.6, 60);
    }
    CGFloat pixelsToPoints = MAX(screenW / imgW, screenH / imgH);
    CGFloat drawnWidth = imgW * pixelsToPoints;
    CGFloat drawnHeight = imgH * pixelsToPoints;
    CGFloat offsetX = (screenW - drawnWidth) * 0.5;
    CGFloat offsetY = (screenH - drawnHeight) * 0.5;
    CGFloat x = minX * pixelsToPoints + offsetX;
    CGFloat y = minY * pixelsToPoints + offsetY;
    CGFloat w = (maxX - minX) * pixelsToPoints;
    CGFloat h = (maxY - minY) * pixelsToPoints;
    // Keep the capsule close to the glyphs so adjacent OCR lines do not merge
    // into one dense wall of boxes.
    x -= 2;
    y -= 2;
    w += 4;
    h = MAX(h + 4, 18.0);
    x = MIN(MAX(x, 0), MAX(screenW - 1, 0));
    y = MIN(MAX(y, 0), MAX(screenH - 1, 0));
    w = MIN(MAX(w, 1), screenW - x);
    h = MIN(MAX(h, 1), screenH - y);
    return CGRectMake(x, y, w, h);
}

- (void)yu_fullscreentranslate_buildToolbar:(UIView *)root {
    // Slightly taller and fully pill-shaped so the ends feel soft rather than cut off.
    CGFloat barH = 42.0;
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 236.0, barH)];
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    bar.layer.cornerRadius = barH * 0.5;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    bar.layer.shadowColor = [UIColor blackColor].CGColor;
    bar.layer.shadowOpacity = 0.25;
    bar.layer.shadowRadius = 10.0;
    bar.layer.shadowOffset = CGSizeMake(0, 5);
    [root addSubview:bar];
    UILayoutGuide *safe = root.safeAreaLayoutGuide;
    NSLayoutConstraint *preferredWidth = [bar.widthAnchor constraintEqualToConstant:236.0];
    preferredWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        preferredWidth,
        [bar.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor constant:-24.0],
        [bar.heightAnchor constraintEqualToConstant:barH],
        [bar.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [bar.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8.0]
    ]];

    BOOL reduceTransparency = UIAccessibilityIsReduceTransparencyEnabled();
    UIBlurEffect *effect = reduceTransparency ? nil :
        [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark];
    UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:effect];
    glass.frame = bar.bounds;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    glass.userInteractionEnabled = NO;
    glass.layer.cornerRadius = barH * 0.5;
    glass.layer.cornerCurve = kCACornerCurveContinuous;
    glass.layer.borderWidth = 0.65;
    glass.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.26].CGColor;
    glass.clipsToBounds = YES;
    if (reduceTransparency) glass.backgroundColor = [UIColor colorWithWhite:0.20 alpha:1];
    else glass.contentView.backgroundColor = [UIColor colorWithWhite:0.55 alpha:0.08];
    [bar addSubview:glass];

    YuFullScreenTranslateToolbarShine *shine = [[YuFullScreenTranslateToolbarShine alloc] initWithFrame:glass.bounds];
    shine.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [glass.contentView addSubview:shine];

    UIStackView *controls = [[UIStackView alloc] initWithFrame:bar.bounds];
    controls.translatesAutoresizingMaskIntoConstraints = NO;
    controls.axis = UILayoutConstraintAxisHorizontal;
    controls.alignment = UIStackViewAlignmentFill;
    controls.distribution = UIStackViewDistributionFill;
    [bar addSubview:controls];
    [NSLayoutConstraint activateConstraints:@[
        [controls.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:6],
        [controls.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-6],
        [controls.topAnchor constraintEqualToAnchor:bar.topAnchor],
        [controls.bottomAnchor constraintEqualToAnchor:bar.bottomAnchor]
    ]];

    UIButton *copyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    copyButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [copyButton setTitle:@"复制" forState:UIControlStateNormal];
    [copyButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [copyButton addTarget:self action:@selector(yu_fullscreentranslate_copyAll) forControlEvents:UIControlEventTouchUpInside];
    [controls addArrangedSubview:copyButton];
    [copyButton.widthAnchor constraintEqualToConstant:56.0].active = YES;

    UIButton *toggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    toggleButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
    [toggleButton setTitle:@"显示原文" forState:UIControlStateNormal];
    _translationToggleButton = toggleButton;
    [_translationToggleButton setTitle:_showTranslationText ? @"显示原文" : @"显示译文" forState:UIControlStateNormal];
    [toggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [toggleButton addTarget:self action:@selector(yu_fullscreentranslate_toggleText) forControlEvents:UIControlEventTouchUpInside];
    [controls addArrangedSubview:toggleButton];
    [toggleButton.widthAnchor constraintEqualToConstant:104.0].active = YES;

    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    closeButton.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [closeButton setTitle:@"完成" forState:UIControlStateNormal];
    [closeButton setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
    [closeButton addTarget:self action:@selector(yu_fullscreentranslate_dismiss) forControlEvents:UIControlEventTouchUpInside];
    [controls addArrangedSubview:closeButton];
    [closeButton.widthAnchor constraintEqualToConstant:60.0].active = YES;
}

- (void)yu_fullscreentranslate_toggleText {
    _showTranslationText = !_showTranslationText;
    [_translationToggleButton setTitle:_showTranslationText ? @"显示原文" : @"显示译文" forState:UIControlStateNormal];
    // Hide the complete overlay, including its dark tint, not the screenshot or toolbar.
    _translationLayer.hidden = !_showTranslationText || _lineViews.count == 0;
    for (YuFullScreenTranslateLineView *view in _lineViews) {
        // Restoring translations starts from a predictable all-translated state.
        view.showsTranslation = YES;
        [view yu_fullscreentranslate_updateText];
    }
}

- (void)yu_fullscreentranslate_copyAll {
    NSMutableArray *parts = [NSMutableArray array];
    for (YuFullScreenTranslateLine *line in _lines) {
        NSString *text = _showTranslationText && line.dst.length > 0 ? line.dst : line.src;
        if (text.length > 0) {
            [parts addObject:text];
        }
    }
    NSString *joined = [parts componentsJoinedByString:@"\n"];
    if (joined.length > 0) {
        [UIPasteboard generalPasteboard].string = joined;
    }
}

@end

@implementation YuFullScreenTranslateLineView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        // A visible neutral-gray capsule remains distinguishable on black
        // screens while still letting the captured background show through.
        self.backgroundColor = [UIColor colorWithWhite:0.24 alpha:0.80];
        self.layer.cornerRadius = 4;
        self.clipsToBounds = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(yu_fullscreentranslate_handleTap)];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)yu_fullscreentranslate_handleTap {
    if (self.yu_fullscreentranslate_onToggle) {
        self.yu_fullscreentranslate_onToggle(self);
    }
}

- (void)yu_fullscreentranslate_setLine:(YuFullScreenTranslateLine *)line {
    _line = line;
    [self yu_fullscreentranslate_updateText];
}

- (void)yu_fullscreentranslate_updateText {
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    // Individual-line taps reveal screenshot pixels too; never redraw OCR source text.
    self.backgroundColor = _showsTranslation
        ? [UIColor colorWithWhite:0.24 alpha:0.80] : UIColor.clearColor;
    if (!_showsTranslation) return;
    NSString *text = _line.dst;
    if (text.length == 0) {
        return;
    }
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds, 4, 2)];
    label.text = text;
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:15] ?: [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.55;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    // Keep each OCR result on one compact line to avoid neighboring boxes
    // stacking into a dense white/black wall.
    label.numberOfLines = 1;
    [self addSubview:label];
}

@end
