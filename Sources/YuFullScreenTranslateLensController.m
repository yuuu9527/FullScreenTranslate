#import "YuFullScreenTranslateLensController.h"
#import "YuFullScreenTranslateLensGlassView.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import "YuFullScreenTranslateGlass.h"
#import "YuFullScreenTranslateLensMotion.h"

static CGFloat yu_fullscreentranslate_lens_Clamp(CGFloat value, CGFloat low, CGFloat high) {
    return MIN(MAX(value, low), high);
}

static CGFloat yu_fullscreentranslate_lens_Number(CGFloat value, CGFloat fallback) {
    return isfinite(value) ? value : fallback;
}

static BOOL yu_fullscreentranslate_lens_ValidBounds(CGRect bounds) {
    return isfinite(bounds.origin.x) && isfinite(bounds.origin.y) &&
        isfinite(bounds.size.width * 6.0) && isfinite(bounds.size.height * 6.0) &&
        bounds.size.width > 0.0 && bounds.size.height > 0.0 &&
        isfinite(CGRectGetMaxX(bounds)) && isfinite(CGRectGetMaxY(bounds));
}

@interface YuFullScreenTranslateLensController () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) UIImage *frozenImage;
@property (nonatomic, copy) dispatch_block_t closeHandler;
@property (nonatomic, strong) UIImageView *backgroundImageView;
@property (nonatomic, strong) UIView *lens;
@property (nonatomic, strong) UIView *lensContent;
@property (nonatomic, strong) UIImageView *lensImageView;
@property (nonatomic, strong) YuFullScreenTranslateGlass *yu_fullscreentranslate_copyPlate;
@property (nonatomic, weak) UITapGestureRecognizer *exitTap;
@property (nonatomic, strong) UIButton *yu_fullscreentranslate_lens_copyButton;
@property (nonatomic, strong) YuFullScreenTranslateLensGlassView *yu_fullscreentranslate_lens_glassView;
@property (nonatomic, strong) CAGradientLayer *yu_fullscreentranslate_lens_glassBevel;
@property (nonatomic, strong) CAShapeLayer *yu_fullscreentranslate_lens_glassBevelMask;
@property (nonatomic, strong) CAGradientLayer *yu_fullscreentranslate_lens_glassRim;
@property (nonatomic, strong) CAShapeLayer *yu_fullscreentranslate_lens_glassRimMask;
@property (nonatomic, strong) CAShapeLayer *yu_fullscreentranslate_lens_glassOutline;
@property (nonatomic) CGFloat zoom;
@property (nonatomic) CGFloat requestedDiameter;
@property (nonatomic) CGFloat effectiveDiameter;
@property (nonatomic) CGPoint normalizedFocus;
@property (nonatomic) CGPoint sampleCenter;
@property (nonatomic) CGRect lastBounds;
@property (nonatomic) BOOL hasLayout;
@property (nonatomic) BOOL closed;
@property (nonatomic) BOOL copying;
@end

@implementation YuFullScreenTranslateLensController

- (instancetype)initWithImage:(UIImage *)image onClose:(dispatch_block_t)onClose {
    // UIKit and the caller's capture/window lifecycle must run on the main thread.
    if (![NSThread isMainThread]) return nil;
    UIImage *still = image.images.firstObject ?: image;
    CGSize size = still.size;
    if (!still || !isfinite(size.width) || !isfinite(size.height) ||
        size.width <= 0.0 || size.height <= 0.0) return nil;
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _frozenImage = [still copy]; // Both image views share this immutable snapshot.
        _closeHandler = [onClose copy];
        _zoom = 2.5;
        _requestedDiameter = 190;
        _normalizedFocus = CGPointMake(.5, 421./852.);
        self.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    self.view.opaque = YES;
    self.view.userInteractionEnabled = YES; // Outside-lens touches stop here, never pass through.
    self.view.accessibilityViewIsModal = YES;

    self.backgroundImageView = [[UIImageView alloc] initWithImage:self.frozenImage];
    self.backgroundImageView.contentMode = UIViewContentModeScaleToFill;
    self.backgroundImageView.userInteractionEnabled = NO;
    self.backgroundImageView.isAccessibilityElement = NO;
    [self.view addSubview:self.backgroundImageView];

    self.lens = [[UIView alloc] initWithFrame:CGRectZero];
    self.lens.backgroundColor = UIColor.clearColor;
    self.lens.layer.shadowColor = UIColor.blackColor.CGColor;
    self.lens.layer.shadowOpacity = 0.20f;
    self.lens.layer.shadowRadius = 15.0;
    self.lens.layer.shadowOffset = CGSizeMake(0.0, 7.0);
    self.lens.isAccessibilityElement = YES;
    self.lens.accessibilityLabel = @"冻结画面放大镜";
    self.lens.accessibilityHint = @"全屏拖动移镜，双指缩放，双击镜外退出，也可使用逃脱手势";
    self.lens.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"放大" target:self selector:@selector(yu_fullscreentranslate_lens_accessibilityZoomIn:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"缩小" target:self selector:@selector(yu_fullscreentranslate_lens_accessibilityZoomOut:)]
    ];
    [self.view addSubview:self.lens];

    self.lensContent = [[UIView alloc] initWithFrame:CGRectZero];
    self.lensContent.clipsToBounds = YES;
    self.lensContent.userInteractionEnabled = NO;
    [self.lens addSubview:self.lensContent];
    self.lensImageView = [[UIImageView alloc] initWithImage:self.frozenImage];
    self.lensImageView.contentMode = UIViewContentModeScaleToFill;
    self.lensImageView.userInteractionEnabled = NO;
    self.lensImageView.isAccessibilityElement = NO;
    [self.lensContent addSubview:self.lensImageView];

    // Metal only samples the already frozen image. The original image view stays underneath
    // as a functional fallback if Metal/texture creation is unavailable.
    self.yu_fullscreentranslate_lens_glassView = [[YuFullScreenTranslateLensGlassView alloc] initWithImage:self.frozenImage];
    self.yu_fullscreentranslate_lens_glassView.userInteractionEnabled = NO;
    self.yu_fullscreentranslate_lens_glassView.isAccessibilityElement = NO;
    if (self.yu_fullscreentranslate_lens_glassView) [self.lensContent addSubview:self.yu_fullscreentranslate_lens_glassView];

    self.yu_fullscreentranslate_lens_glassOutline = [CAShapeLayer layer];
    self.yu_fullscreentranslate_lens_glassOutline.fillColor = UIColor.clearColor.CGColor;
    self.yu_fullscreentranslate_lens_glassOutline.strokeColor = [UIColor colorWithWhite:0.02 alpha:0.22].CGColor;
    self.yu_fullscreentranslate_lens_glassOutline.lineWidth = 0.65;
    [self.lens.layer addSublayer:self.yu_fullscreentranslate_lens_glassOutline];

    // A restrained narrow bevel; colored highlights come from image dispersion, not paint.
    self.yu_fullscreentranslate_lens_glassBevel = [CAGradientLayer layer];
    self.yu_fullscreentranslate_lens_glassBevel.type = kCAGradientLayerConic;
    self.yu_fullscreentranslate_lens_glassBevel.startPoint = CGPointMake(0.5, 0.5);
    self.yu_fullscreentranslate_lens_glassBevel.endPoint = CGPointMake(0.5, 0.0);
    self.yu_fullscreentranslate_lens_glassBevel.colors = @[
        (id)[UIColor colorWithWhite:1 alpha:0.06].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.008].CGColor,
        (id)[UIColor colorWithWhite:0.05 alpha:0.06].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.045].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.008].CGColor,
        (id)[UIColor colorWithWhite:0.03 alpha:0.05].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.075].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.06].CGColor
    ];
    self.yu_fullscreentranslate_lens_glassBevelMask = [CAShapeLayer layer];
    self.yu_fullscreentranslate_lens_glassBevelMask.fillColor = UIColor.clearColor.CGColor;
    self.yu_fullscreentranslate_lens_glassBevelMask.strokeColor = UIColor.whiteColor.CGColor;
    self.yu_fullscreentranslate_lens_glassBevel.mask = self.yu_fullscreentranslate_lens_glassBevelMask;
    [self.lens.layer addSublayer:self.yu_fullscreentranslate_lens_glassBevel];

    self.yu_fullscreentranslate_lens_glassRim = [CAGradientLayer layer];
    self.yu_fullscreentranslate_lens_glassRim.type = kCAGradientLayerConic;
    self.yu_fullscreentranslate_lens_glassRim.startPoint = CGPointMake(0.5, 0.5);
    self.yu_fullscreentranslate_lens_glassRim.endPoint = CGPointMake(0.5, 0.0);
    self.yu_fullscreentranslate_lens_glassRim.colors = @[
        (id)[UIColor colorWithWhite:1 alpha:0.24].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.045].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.20].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.18].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.04].CGColor,
        (id)[UIColor colorWithWhite:0.0 alpha:0.16].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.28].CGColor,
        (id)[UIColor colorWithWhite:1 alpha:0.24].CGColor
    ];
    self.yu_fullscreentranslate_lens_glassRimMask = [CAShapeLayer layer];
    self.yu_fullscreentranslate_lens_glassRimMask.fillColor = UIColor.clearColor.CGColor;
    self.yu_fullscreentranslate_lens_glassRimMask.strokeColor = UIColor.whiteColor.CGColor;
    self.yu_fullscreentranslate_lens_glassRimMask.lineWidth = 1.1;
    self.yu_fullscreentranslate_lens_glassRim.mask = self.yu_fullscreentranslate_lens_glassRimMask;
    [self.lens.layer addSublayer:self.yu_fullscreentranslate_lens_glassRim];

    // All three recognizers share the frozen surface, never the lens hit box.
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(yu_fullscreentranslate_lens_panLens:)];
    pan.maximumNumberOfTouches = 1;
    pan.delegate = self;
    [self.view addGestureRecognizer:pan];
    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(yu_fullscreentranslate_lens_pinchLens:)];
    pinch.delegate = self;
    [self.view addGestureRecognizer:pinch];
    UITapGestureRecognizer *exit = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(yu_fullscreentranslate_lens_doubleTapLens:)];
    exit.numberOfTapsRequired = 2;
    exit.delegate = self;
    [self.view addGestureRecognizer:exit];
    self.exitTap = exit;
    self.yu_fullscreentranslate_copyPlate = [[YuFullScreenTranslateGlass alloc] initWithImage:self.frozenImage];
    [self.view addSubview:self.yu_fullscreentranslate_copyPlate];
    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *style = UIButtonConfiguration.plainButtonConfiguration;
    style.title = @"仅复制";
    style.image = [UIImage systemImageNamed:@"doc.on.doc" withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular]];
    style.baseForegroundColor = UIColor.whiteColor;
    style.imagePadding = 6;
    style.contentInsets = NSDirectionalEdgeInsetsZero;
    style.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    copy.configuration = style;
    copy.accessibilityHint = @"复制带镜片的定格图并关闭，不存相册";
    [copy addTarget:self action:@selector(yu_fullscreentranslate_lens_copyOnly) forControlEvents:UIControlEventTouchUpInside];
    self.yu_fullscreentranslate_lens_copyButton = copy;
    [self.view addSubview:copy];
    self.view.accessibilityElements = @[self.lens,copy];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    if (!yu_fullscreentranslate_lens_ValidBounds(bounds)) return;
    self.backgroundImageView.frame = bounds;
    CGFloat available = MAX(1.0, MIN(bounds.size.width, bounds.size.height) - 16.0);
    self.effectiveDiameter = MIN(self.requestedDiameter, available);
    if (!self.hasLayout || !CGRectEqualToRect(bounds, self.lastBounds)) {
        self.sampleCenter = CGPointMake(CGRectGetMinX(bounds) + self.normalizedFocus.x * bounds.size.width,
                                        CGRectGetMinY(bounds) + self.normalizedFocus.y * bounds.size.height);
    }
    self.lastBounds = bounds;
    self.hasLayout = YES;
    [self yu_fullscreentranslate_lens_clampAndRememberCenter];
    CGFloat d = self.effectiveDiameter;
    CGRect circle = CGRectMake(0.0, 0.0, d, d);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.lens.bounds = circle;
    self.lensContent.frame = circle;
    self.lensContent.layer.cornerRadius = d * 0.5;
    self.lens.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:circle].CGPath;
    self.yu_fullscreentranslate_lens_glassView.frame = circle;
    CGFloat bevel = MIN(7.0, MAX(3.5, d * 0.024));
    self.yu_fullscreentranslate_lens_glassOutline.frame = circle;
    self.yu_fullscreentranslate_lens_glassOutline.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(circle, 0.6, 0.6)].CGPath;
    self.yu_fullscreentranslate_lens_glassBevel.frame = circle;
    self.yu_fullscreentranslate_lens_glassBevelMask.frame = circle;
    self.yu_fullscreentranslate_lens_glassBevelMask.lineWidth = bevel;
    self.yu_fullscreentranslate_lens_glassBevelMask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(circle, bevel * 0.5 + 1.5, bevel * 0.5 + 1.5)].CGPath;
    self.yu_fullscreentranslate_lens_glassRim.frame = circle;
    self.yu_fullscreentranslate_lens_glassRimMask.frame = circle;
    self.yu_fullscreentranslate_lens_glassRimMask.path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(circle, 1.4, 1.4)].CGPath;
    [CATransaction commit];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGRect buttonFrame = CGRectMake(CGRectGetMidX(bounds)-52.5, CGRectGetMaxY(bounds)-safe.bottom-52, 105, 44);
    self.yu_fullscreentranslate_lens_copyButton.frame = buttonFrame;
    self.yu_fullscreentranslate_copyPlate.frame = buttonFrame;
    [self yu_fullscreentranslate_lens_updateLensImage];
}

- (void)yu_fullscreentranslate_lens_clampAndRememberCenter {
    CGRect b = self.view.bounds;
    if (!yu_fullscreentranslate_lens_ValidBounds(b)) return;
    // Clamp the actual center, NOT a separate sampling point. At a screen edge
    // half the lens may be offscreen; >= 70 pt remain on each axis on normal screens.
    // Keeping the center inside the capture is stricter than the 30 pt visibility floor.
    self.sampleCenter = CGPointMake(yu_fullscreentranslate_lens_Clamp(yu_fullscreentranslate_lens_Number(self.sampleCenter.x, CGRectGetMidX(b)), CGRectGetMinX(b), CGRectGetMaxX(b)),
                                    yu_fullscreentranslate_lens_Clamp(yu_fullscreentranslate_lens_Number(self.sampleCenter.y, CGRectGetMidY(b)), CGRectGetMinY(b), CGRectGetMaxY(b)));
    self.normalizedFocus = CGPointMake((self.sampleCenter.x - CGRectGetMinX(b)) / b.size.width,
                                       (self.sampleCenter.y - CGRectGetMinY(b)) / b.size.height);
}

- (void)yu_fullscreentranslate_lens_updateLensImage {
    CGRect b = self.view.bounds;
    if (!self.hasLayout || !yu_fullscreentranslate_lens_ValidBounds(b)) return;
    CGFloat half = self.effectiveDiameter * 0.5;
    CGFloat z = self.zoom;
    // The frozen background maps to bounds (ScaleToFill), so subtract bounds.origin.
    // No capture or CPU bitmap allocation occurs during gestures; Metal redraws the immutable texture on demand.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.lens.center = self.sampleCenter;
    self.lensImageView.frame = CGRectMake(half - (self.lens.center.x - CGRectGetMinX(b)) * z,
                                          half - (self.lens.center.y - CGRectGetMinY(b)) * z,
                                          b.size.width * z, b.size.height * z);
    // Shift reflection direction slightly as the glass moves, while the image center remains exact.
    CGFloat angle = (self.normalizedFocus.x - 0.5) * 0.20 + (self.normalizedFocus.y - 0.5) * 0.10;
    CATransform3D reflection = CATransform3DMakeRotation(angle, 0, 0, 1);
    self.yu_fullscreentranslate_lens_glassBevel.transform = reflection;
    self.yu_fullscreentranslate_lens_glassRim.transform = reflection;
    [self.yu_fullscreentranslate_lens_glassView yu_fullscreentranslate_lens_updateForBounds:b center:self.sampleCenter zoom:z diameter:self.effectiveDiameter];
    self.lens.accessibilityValue = [NSString stringWithFormat:@"%.1f 倍", (double)z];
    [CATransaction commit];
}

- (void)yu_fullscreentranslate_lens_panLens:(UIPanGestureRecognizer *)recognizer {
    if (self.closed || !self.hasLayout) return;
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged) {
        if (recognizer.numberOfTouches != 1) { [recognizer setTranslation:CGPointZero inView:self.view]; return; }
        CGPoint delta = [recognizer translationInView:self.view];
        [recognizer setTranslation:CGPointZero inView:self.view];
        if (!isfinite(delta.x) || !isfinite(delta.y)) return;
        self.sampleCenter = CGPointMake(self.sampleCenter.x + delta.x, self.sampleCenter.y + delta.y);
        [self yu_fullscreentranslate_lens_clampAndRememberCenter];
        [self yu_fullscreentranslate_lens_updateLensImage];
    }
}

- (void)yu_fullscreentranslate_lens_pinchLens:(UIPinchGestureRecognizer *)recognizer {
    if (self.closed || !self.hasLayout) return;
    if (recognizer.state == UIGestureRecognizerStateBegan || recognizer.state == UIGestureRecognizerStateChanged) {
        CGFloat scale = recognizer.scale;
        recognizer.scale = 1.0; // Incremental deltas: no stale begin-center/zoom during simultaneous pan.
        if (!isfinite(scale) || scale <= 0.0) return;
        [self yu_fullscreentranslate_lens_setLensZoom:yu_fullscreentranslate_lensZoom(self.zoom,scale)];
    }
}

- (void)yu_fullscreentranslate_lens_setLensZoom:(CGFloat)zoom {
    if (self.closed) return;
    self.zoom = yu_fullscreentranslate_lens_Clamp(yu_fullscreentranslate_lens_Number(zoom, self.zoom), 1.0, 6.0);
    [self yu_fullscreentranslate_lens_updateLensImage];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)first shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)second {
    return first != self.exitTap && second != self.exitTap;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (self.closed || self.copying) return NO;
    if (recognizer != self.exitTap) return YES;
    CGPoint p = [touch locationInView:self.view];
    if (CGRectContainsPoint(self.yu_fullscreentranslate_lens_copyButton.frame, p)) return NO;
    return yu_fullscreentranslate_outsideLens(p.x-self.sampleCenter.x, p.y-self.sampleCenter.y, self.effectiveDiameter);
}

- (BOOL)yu_fullscreentranslate_lens_accessibilityZoomIn:(UIAccessibilityCustomAction *)action {
    if (self.closed) return NO;
    [self yu_fullscreentranslate_lens_setLensZoom:self.zoom + 0.5];
    return YES;
}

- (BOOL)yu_fullscreentranslate_lens_accessibilityZoomOut:(UIAccessibilityCustomAction *)action {
    if (self.closed) return NO;
    [self yu_fullscreentranslate_lens_setLensZoom:self.zoom - 0.5];
    return YES;
}

- (void)yu_fullscreentranslate_lens_doubleTapLens:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateRecognized) [self yu_fullscreentranslate_lens_closeExplicitly];
}

- (BOOL)accessibilityPerformEscape {
    [self yu_fullscreentranslate_lens_closeExplicitly];
    return YES;
}

// Composite from the immutable input. A Metal drawable may be unavailable when
// the user taps copy, so do not render a CAMetalLayer or capture the display again.
- (void)yu_fullscreentranslate_lens_copyOnly {
    if (self.closed || self.copying || !self.hasLayout) return;
    self.copying = YES;
    CGRect bounds = self.view.bounds;
    CGRect circle = self.lens.frame;
    CGFloat z = self.zoom;
    CGPoint p = self.sampleCenter;
    UIImage *still = self.frozenImage;
    @try {
        UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
        fmt.scale = MIN(UIScreen.mainScreen.scale, MAX(1, 4096.0 / MAX(bounds.size.width,bounds.size.height)));
        fmt.opaque = YES;
        UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size format:fmt];
        UIImage *composed = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [UIColor.blackColor setFill];
            UIRectFill(bounds);
            [still drawInRect:bounds];
            UIBezierPath *clip = [UIBezierPath bezierPathWithOvalInRect:circle];
            CGContextSaveGState(ctx.CGContext);
            CGContextSetShadowWithColor(ctx.CGContext, CGSizeMake(0,7),15, [UIColor colorWithWhite:0 alpha:.25].CGColor);
            [clip fill];
            CGContextRestoreGState(ctx.CGContext);
            CGContextSaveGState(ctx.CGContext);
            [clip addClip];
            CGContextSetInterpolationQuality(ctx.CGContext,kCGInterpolationHigh);
            [still drawInRect:CGRectMake((1-z)*p.x,(1-z)*p.y,bounds.size.width*z,bounds.size.height*z)];
            CGContextRestoreGState(ctx.CGContext);
            [[UIColor colorWithWhite:1 alpha:.33] setStroke];
            clip.lineWidth = 1;
            [clip stroke];
        }];
        if (composed.CGImage) {
            UIPasteboard.generalPasteboard.image = composed;
            [self yu_fullscreentranslate_lens_closeExplicitly];
            return;
        }
    } @catch (__unused NSException *exception) {}
    self.copying = NO;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"复制失败，请重试");
}

- (void)yu_fullscreentranslate_lens_closeExplicitly {
    if (self.closed) return;
    dispatch_block_t done = self.closeHandler;
    [self yu_fullscreentranslate_invalidate];
    if (done) done();
}

- (void)yu_fullscreentranslate_invalidate {
    if (self.closed) return;
    self.closed = YES;
    self.closeHandler = nil;
    self.viewIfLoaded.userInteractionEnabled = NO;
    [self.yu_fullscreentranslate_lens_glassView yu_fullscreentranslate_lens_releaseResources];
    self.backgroundImageView.image = nil;
    self.lensImageView.image = nil;
    self.frozenImage = nil;
}

- (BOOL)shouldAutorotate { return NO; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskAll; }
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }

@end
