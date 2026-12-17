#import "YuFullScreenTranslateOverlay.h"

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
@property (nonatomic, assign) BOOL splitMode;
@property (nonatomic, assign) BOOL showTranslationText;
@property (nonatomic, strong) UIImageView *screenshotView;
@property (nonatomic, strong) UIScrollView *splitList;
@property (nonatomic, strong) NSMutableArray<YuFullScreenTranslateLineView *> *lineViews;
@property (nonatomic, strong) UIViewController *hostController;
@property (nonatomic, strong) UIButton *translationToggleButton;
@property (nonatomic, strong) UIView *contentView;
@property (nonatomic, strong) UIView *floatingResultCard;
@property (nonatomic, strong) UILabel *floatingTitleLabel;
@property (nonatomic, strong) UILabel *floatingDetailLabel;
@property (nonatomic, strong) UIButton *floatingExpandButton;
@property (nonatomic, strong) UIButton *floatingCloseButton;
@property (nonatomic, assign) BOOL isCollapsedToFloating;
- (void)yu_fullscreentranslate_collapseToFloating;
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
                                                           lines:(NSArray<YuFullScreenTranslateLine *> *)lines
                                                        splitMode:(BOOL)splitMode {
    self.frame = [UIScreen mainScreen].bounds;
    self.windowLevel = UIWindowLevelStatusBar + 10;
    self.hidden = NO;
    self.backgroundColor = [UIColor clearColor];
    _screenshot = screenshot;
    _lines = lines ?: @[];
    _splitMode = splitMode;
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
                                                       lines:(NSArray<YuFullScreenTranslateLine *> *)lines
                                                    splitMode:(BOOL)splitMode {
    UIWindowScene *scene = yu_fullscreentranslate_overlayScene();
    YuFullScreenTranslateOverlayWindow *window = scene
        ? [[self alloc] initWithWindowScene:scene]
        : [[self alloc] initWithFrame:[UIScreen mainScreen].bounds];
    [window yu_fullscreentranslate_configureWithScreenshot:screenshot lines:lines splitMode:splitMode];
    return window;
}

- (void)yu_fullscreentranslate_show {
    self.hidden = NO;
    [self makeKeyAndVisible];
}

- (void)yu_fullscreentranslate_showFloatingResult {
    [self yu_fullscreentranslate_collapseToFloating];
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

    if (_splitMode) {
        [self yu_fullscreentranslate_buildSplitUI:_contentView];
    } else {
        [self yu_fullscreentranslate_buildInPlaceUI:_contentView];
    }
    [self yu_fullscreentranslate_buildToolbar:_contentView];
    [self yu_fullscreentranslate_buildFloatingResultCard:root];
}

- (void)yu_fullscreentranslate_buildFloatingResultCard:(UIView *)root {
    CGFloat screenWidth = CGRectGetWidth(UIScreen.mainScreen.bounds);
    CGFloat width = MIN(MAX(screenWidth - 24.0, 260.0), 360.0);
    CGFloat height = 94.0;
    _floatingResultCard = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, height)];
    _floatingResultCard.backgroundColor = [UIColor colorWithWhite:0.10 alpha:0.96];
    _floatingResultCard.layer.cornerRadius = 16.0;
    _floatingResultCard.layer.borderWidth = 1.0;
    _floatingResultCard.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    _floatingResultCard.layer.shadowColor = [UIColor blackColor].CGColor;
    _floatingResultCard.layer.shadowOpacity = 0.28;
    _floatingResultCard.layer.shadowRadius = 12.0;
    _floatingResultCard.layer.shadowOffset = CGSizeMake(0, 5);
    _floatingResultCard.hidden = YES;

    _floatingTitleLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 12, width - 126, 21)];
    _floatingTitleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    _floatingTitleLabel.textColor = [UIColor whiteColor];
    _floatingTitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    NSUInteger translatedCount = 0;
    for (YuFullScreenTranslateLine *line in _lines) {
        if (line.translationAvailable && line.dst.length > 0) translatedCount++;
    }
    _floatingTitleLabel.text = [NSString stringWithFormat:@"全屏翻译 · %lu 条", (unsigned long)translatedCount];
    [_floatingResultCard addSubview:_floatingTitleLabel];

    _floatingDetailLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 37, width - 126, 43)];
    _floatingDetailLabel.font = [UIFont systemFontOfSize:12];
    _floatingDetailLabel.textColor = [UIColor colorWithWhite:0.84 alpha:1.0];
    _floatingDetailLabel.numberOfLines = 2;
    _floatingDetailLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    YuFullScreenTranslateLine *previewLine = nil;
    for (YuFullScreenTranslateLine *line in _lines) {
        if (line.translationAvailable && line.dst.length > 0) { previewLine = line; break; }
    }
    _floatingDetailLabel.text = previewLine.dst ?: @"翻译已完成，点“展开”查看屏幕译文";
    [_floatingResultCard addSubview:_floatingDetailLabel];

    _floatingExpandButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _floatingExpandButton.frame = CGRectMake(width - 100, 27, 58, 40);
    _floatingExpandButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.13];
    _floatingExpandButton.layer.cornerRadius = 12.0;
    _floatingExpandButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [_floatingExpandButton setTitle:@"展开" forState:UIControlStateNormal];
    [_floatingExpandButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_floatingExpandButton addTarget:self action:@selector(yu_fullscreentranslate_expandFromFloating) forControlEvents:UIControlEventTouchUpInside];
    [_floatingResultCard addSubview:_floatingExpandButton];

    _floatingCloseButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _floatingCloseButton.frame = CGRectMake(width - 40, 27, 30, 40);
    _floatingCloseButton.titleLabel.font = [UIFont systemFontOfSize:22 weight:UIFontWeightRegular];
    [_floatingCloseButton setTitle:@"×" forState:UIControlStateNormal];
    [_floatingCloseButton setTitleColor:[UIColor colorWithWhite:0.9 alpha:1.0] forState:UIControlStateNormal];
    [_floatingCloseButton addTarget:self action:@selector(yu_fullscreentranslate_dismiss) forControlEvents:UIControlEventTouchUpInside];
    [_floatingResultCard addSubview:_floatingCloseButton];

    UIPanGestureRecognizer *drag = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(yu_fullscreentranslate_handleFloatingCardDrag:)];
    drag.cancelsTouchesInView = NO;
    [_floatingResultCard addGestureRecognizer:drag];
    [root addSubview:_floatingResultCard];
}

- (void)yu_fullscreentranslate_buildInPlaceUI:(UIView *)root {
    CGRect bounds = root.bounds;

    _screenshotView = [[UIImageView alloc] initWithFrame:bounds];
    _screenshotView.image = _screenshot;
    _screenshotView.contentMode = UIViewContentModeScaleAspectFill;
    _screenshotView.userInteractionEnabled = YES;
    [root addSubview:_screenshotView];

    UIView *dim = [[UIView alloc] initWithFrame:bounds];
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    dim.userInteractionEnabled = YES;
    [root addSubview:dim];

    CGFloat screenW = bounds.size.width;
    CGFloat imgW = MAX(_screenshot.size.width, 1) * MAX(_screenshot.scale, 1);
    CGFloat imgH = MAX(_screenshot.size.height, 1) * MAX(_screenshot.scale, 1);

    for (YuFullScreenTranslateLine *line in _lines) {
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
}

- (void)yu_fullscreentranslate_buildSplitUI:(UIView *)root {
    CGRect bounds = root.bounds;
    CGFloat midX = bounds.size.width * 0.5;

    _screenshotView = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, midX, bounds.size.height)];
    _screenshotView.image = _screenshot;
    _screenshotView.contentMode = UIViewContentModeScaleAspectFit;
    _screenshotView.backgroundColor = [UIColor blackColor];
    [root addSubview:_screenshotView];

    UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(midX, 0, 0.5, bounds.size.height)];
    divider.backgroundColor = [UIColor colorWithWhite:1 alpha:0.3];
    [root addSubview:divider];

    _splitList = [[UIScrollView alloc] initWithFrame:CGRectMake(midX + 0.5, 0, bounds.size.width - midX - 0.5, bounds.size.height)];
    _splitList.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    [root addSubview:_splitList];

    CGFloat y = 12;
    for (YuFullScreenTranslateLine *line in _lines) {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(10, y, _splitList.frame.size.width - 20, 0)];
        label.numberOfLines = 0;
        label.font = [UIFont systemFontOfSize:15];
        label.textColor = [UIColor whiteColor];
        NSString *text = _showTranslationText ? (line.dst.length > 0 ? line.dst : line.src) : line.src;
        label.text = text;
        [label sizeToFit];
        label.frame = CGRectMake(10, y, _splitList.frame.size.width - 20, label.frame.size.height);
        [_splitList addSubview:label];

        UILabel *srcLabel = [[UILabel alloc] initWithFrame:CGRectMake(10, y + label.frame.size.height + 2, _splitList.frame.size.width - 20, 0)];
        srcLabel.numberOfLines = 0;
        srcLabel.font = [UIFont systemFontOfSize:12];
        srcLabel.textColor = [UIColor colorWithWhite:0.65 alpha:1];
        srcLabel.text = line.src;
        [srcLabel sizeToFit];
        srcLabel.frame = CGRectMake(10, y + label.frame.size.height + 2, _splitList.frame.size.width - 20, srcLabel.frame.size.height);
        [_splitList addSubview:srcLabel];

        y += label.frame.size.height + srcLabel.frame.size.height + 18;
    }
    _splitList.contentSize = CGSizeMake(_splitList.frame.size.width, MAX(y + 12, _splitList.frame.size.height + 1));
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
    // Pad the Vision glyph bounds with an opaque neutral mask so source pixels
    // do not remain readable at the edge of the recognition rectangle.
    x -= 4;
    y -= 4;
    w += 8;
    h = MAX(h + 8, 25);
    x = MIN(MAX(x, 0), MAX(screenW - 1, 0));
    y = MIN(MAX(y, 0), MAX(screenH - 1, 0));
    w = MIN(MAX(w, 1), screenW - x);
    h = MIN(MAX(h, 1), screenH - y);
    return CGRectMake(x, y, w, h);
}

- (void)yu_fullscreentranslate_buildToolbar:(UIView *)root {
    CGRect bounds = root.bounds;
    CGFloat barW = bounds.size.width;
    CGFloat barH = 44;
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, bounds.size.height - barH - 20, barW, barH)];
    bar.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
    bar.layer.cornerRadius = 12;
    bar.clipsToBounds = YES;
    bar.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;
    [root addSubview:bar];

    UIButton *floatingButton = [UIButton buttonWithType:UIButtonTypeSystem];
    floatingButton.frame = CGRectMake(4, 0, 52, barH);
    [floatingButton setTitle:@"悬浮" forState:UIControlStateNormal];
    [floatingButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    floatingButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [floatingButton addTarget:self action:@selector(yu_fullscreentranslate_collapseToFloating) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:floatingButton];

    UIButton *copyButton = [UIButton buttonWithType:UIButtonTypeSystem];
    copyButton.frame = CGRectMake(56, 0, 58, barH);
    [copyButton setTitle:@"复制" forState:UIControlStateNormal];
    [copyButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    copyButton.titleLabel.font = [UIFont systemFontOfSize:14];
    [copyButton addTarget:self action:@selector(yu_fullscreentranslate_copyAll) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:copyButton];

    UIButton *toggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    toggleButton.frame = CGRectMake(barW / 2 - 45, 0, 90, barH);
    [toggleButton setTitle:@"显示原文" forState:UIControlStateNormal];
    _translationToggleButton = toggleButton;
    [_translationToggleButton setTitle:_showTranslationText ? @"显示原文" : @"显示译文" forState:UIControlStateNormal];
    [toggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    toggleButton.titleLabel.font = [UIFont systemFontOfSize:15];
    [toggleButton addTarget:self action:@selector(yu_fullscreentranslate_toggleText) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:toggleButton];

    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    closeButton.frame = CGRectMake(barW - 58, 0, 50, barH);
    [closeButton setTitle:@"完成" forState:UIControlStateNormal];
    [closeButton setTitleColor:[UIColor systemBlueColor] forState:UIControlStateNormal];
    closeButton.titleLabel.font = [UIFont systemFontOfSize:15];
    [closeButton addTarget:self action:@selector(yu_fullscreentranslate_dismiss) forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:closeButton];
}

- (void)yu_fullscreentranslate_collapseToFloating {
    if (_isCollapsedToFloating || !_floatingResultCard) return;
    _isCollapsedToFloating = YES;
    _contentView.hidden = YES;
    _floatingResultCard.hidden = NO;

    CGRect screenBounds = UIScreen.mainScreen.bounds;
    CGFloat width = CGRectGetWidth(_floatingResultCard.bounds);
    CGFloat height = CGRectGetHeight(_floatingResultCard.bounds);
    CGFloat x = MAX(8.0, CGRectGetWidth(screenBounds) - width - 12.0);
    CGFloat y = MIN(MAX(CGRectGetHeight(screenBounds) * 0.42, 48.0), CGRectGetHeight(screenBounds) - height - 30.0);
    self.frame = CGRectMake(x, y, width, height);
    _hostController.view.frame = self.bounds;
    _floatingResultCard.frame = _hostController.view.bounds;
    [self makeKeyAndVisible];
}

- (void)yu_fullscreentranslate_expandFromFloating {
    if (!_isCollapsedToFloating) return;
    _isCollapsedToFloating = NO;
    self.frame = UIScreen.mainScreen.bounds;
    _hostController.view.frame = self.bounds;
    _contentView.frame = _hostController.view.bounds;
    _contentView.hidden = NO;
    _floatingResultCard.hidden = YES;
    [self makeKeyAndVisible];
}

- (void)yu_fullscreentranslate_handleFloatingCardDrag:(UIPanGestureRecognizer *)pan {
    if (!_isCollapsedToFloating || pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) return;
    CGPoint delta = [pan translationInView:nil];
    CGRect frame = self.frame;
    frame.origin.x += delta.x;
    frame.origin.y += delta.y;
    CGRect screen = UIScreen.mainScreen.bounds;
    frame.origin.x = MIN(MAX(frame.origin.x, 8.0), MAX(CGRectGetWidth(screen) - frame.size.width - 8.0, 8.0));
    frame.origin.y = MIN(MAX(frame.origin.y, 32.0), MAX(CGRectGetHeight(screen) - frame.size.height - 24.0, 32.0));
    self.frame = frame;
    [pan setTranslation:CGPointZero inView:nil];
}

- (void)yu_fullscreentranslate_toggleText {
    _showTranslationText = !_showTranslationText;
    [_translationToggleButton setTitle:_showTranslationText ? @"显示原文" : @"显示译文" forState:UIControlStateNormal];
    for (YuFullScreenTranslateLineView *view in _lineViews) {
        view.showsTranslation = _showTranslationText;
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
        // Fully opaque, high-contrast neutral mask; never let old glyphs bleed through.
        self.backgroundColor = [UIColor colorWithWhite:0.94 alpha:1.0];
        self.layer.borderColor = [UIColor colorWithWhite:0.78 alpha:1.0].CGColor;
        self.layer.borderWidth = 0.5;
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
    NSString *text = _showsTranslation && _line.dst.length > 0 ? _line.dst : _line.src;
    if (text.length == 0) {
        return;
    }
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds, 4, 3)];
    label.text = text;
    label.textColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    label.font = [UIFont fontWithName:@"HelveticaNeue-Medium" size:15] ?: [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.45;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    // One line keeps adjacent OCR regions from colliding vertically; the label
    // scales down for longer target-language strings within the original box.
    label.numberOfLines = 1;
    [self addSubview:label];
}

@end
