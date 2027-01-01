#import "YuFullScreenTranslateGlass.h"
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>

// CPU bitmaps: top row first, sRGB, BGRA bytes. No full-window intermediate.
static CGContextRef yu_fullscreentranslate_glassCreateBitmap(int w, int h) CF_RETURNS_RETAINED {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!space) return NULL;
    CGContextRef bitmap = CGBitmapContextCreate(NULL, w, h, 8, w * 4, space,
        kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(space);
    return bitmap;
}

// A sliding sum per row. Transpose on write so both axes use the same pass.
// Replicate the end pixels when the crop meets the edge of the freeze.
static void yu_fullscreentranslate_glassBox(const simd_uchar4 *src, simd_uchar4 *dst,
                                            int w, int h, int r) {
    const unsigned short width = 2 * r + 1;
    for (int y = 0; y < h; y++, src += w) {
        simd_ushort4 sum = 0;
        for (int i = -r; i <= r; i++) sum += simd_ushort(src[MIN(MAX(i, 0), w - 1)]);
        for (int x = 0; x < w; x++) {
            dst[x * h + y] = simd_uchar((sum + (unsigned short)r) / width);
            sum -= simd_ushort(src[MAX(0, x - r)]);
            sum += simd_ushort(src[MIN(w - 1, x + r + 1)]);
        }
    }
}

static inline simd_float4 yu_fullscreentranslate_glassSample(const simd_uchar4 *src,
                                                              int w, int h, float u, float v) {
    u = fminf(w - 1, fmaxf(0, u));
    v = fminf(h - 1, fmaxf(0, v));
    int x = MIN((int)u, w - 2), y = MIN((int)v, h - 2);
    const simd_uchar4 *p = src + y * w + x;
    simd_float4 a = simd_mix(simd_float(p[0]), simd_float(p[1]), u - x);
    simd_float4 b = simd_mix(simd_float(p[w]), simd_float(p[w + 1]), u - x);
    return simd_mix(a, b, v - y);
}

// Resolve refraction, tint and a single grazing light in one native-scale pass.
static void yu_fullscreentranslate_glassLens(simd_uchar4 *out, int columns, int rows,
                                             const simd_uchar4 *src, int w, int h,
                                             int left, int top, CGSize size, float scale) {
    float width = size.width, radius = size.height * .5f;
    float shoulder = fminf(14, radius * .55f);
    for (int j = 0; j < rows; j++) {
        float y = (j + .5f) * size.height / rows;
        for (int i = 0; i < columns; i++) {
            float x = (i + .5f) * width / columns;
            // Nearest point on the capsule spine gives a continuous rim normal.
            float dx = x - fminf(width - radius, fmaxf(radius, x));
            float dy = y - radius;
            float distance = sqrtf(dx * dx + dy * dy);
            float depth = fmaxf(0, radius - distance);
            float u = x, v = y, light = 0;
            if (depth < shoulder) {
                float nx = dx / distance, ny = dy / distance;
                // Tilt the surface smoothly from flat to vertical. Snell's law
                // gives the inward lookup shift: thickness * tan(incident - bent).
                float t = 1 - depth / shoulder;
                float si = t * t, sb = si / 1.48f;
                float ci = sqrtf(1 - si * si), cb = sqrtf(1 - sb * sb);
                float shift = shoulder * (si * cb - ci * sb) / (ci * cb + si * sb);
                u -= nx * shift;
                v -= ny * shift;
                float facing = fmaxf(0, -.60f * nx - .80f * ny);
                float lip = fminf(1, fmaxf(0, (.68f - depth) * scale + .5f));
                light = facing * (.11f + .54f * (1 - x / width)) * (.89f * lip + .11f * si);
            }
            simd_float4 color = yu_fullscreentranslate_glassSample(src, w, h,
                u * 2 - left - .5f, v * 2 - top - .5f);
            // Roll off only bright backgrounds to protect white foreground text.
            float luma = .072f * color.x + .715f * color.y + .213f * color.z;
            color *= .566f - .0014f * fmaxf(0, luma - 170);
            color += (simd_float4){12, 7, 7, 0};
            color += light * (255.f - color);
            color.w = 255;
            *out++ = simd_uchar(color + .5f);
        }
    }
}

static id yu_fullscreentranslate_glassTexture(UIImage *image, CGRect backdrop, CGSize size, CGFloat scale) {
    // 20 pt covers all three kernels and the bilinear footprint. Refraction
    // points inward. Keep the crop aligned to the two-samples-per-point grid.
    CGRect crop = CGRectIntersection(backdrop, CGRectInset((CGRect){CGPointZero, size}, -20, -20));
    if (CGRectIsEmpty(crop)) return nil;
    int left = ceil(CGRectGetMinX(crop) * 2), top = ceil(CGRectGetMinY(crop) * 2);
    int w = floor(CGRectGetMaxX(crop) * 2) - left, h = floor(CGRectGetMaxY(crop) * 2) - top;
    if (w < 2 || h < 2) return nil;

    CGContextRef tile = yu_fullscreentranslate_glassCreateBitmap(w, h);
    if (!tile) return nil;
    CGContextTranslateCTM(tile, -left, h + top);
    CGContextScaleCTM(tile, 2, -2);
    CGContextSetInterpolationQuality(tile, kCGInterpolationMedium);
    UIGraphicsPushContext(tile);
    [image drawInRect:backdrop blendMode:kCGBlendModeCopy alpha:1]; // honors UIImage orientation
    UIGraphicsPopContext();

    simd_uchar4 *pixels = CGBitmapContextGetData(tile);
    simd_uchar4 *scratch = malloc(w * h * sizeof(*scratch));
    if (!scratch) {
        CGContextRelease(tile);
        return nil;
    }
    // Widths 25, 27, 27 at 2x: effective Gaussian sigma ~6.58 pt.
    for (int pass = 0; pass < 3; pass++) {
        int r = pass == 0 ? 12 : 13;
        yu_fullscreentranslate_glassBox(pixels, scratch, w, h, r);
        yu_fullscreentranslate_glassBox(scratch, pixels, h, w, r);
    }
    free(scratch);

    int columns = lround(size.width * scale), rows = lround(size.height * scale);
    CGContextRef output = yu_fullscreentranslate_glassCreateBitmap(columns, rows);
    id texture = nil;
    if (output) {
        yu_fullscreentranslate_glassLens(CGBitmapContextGetData(output), columns, rows,
                                         pixels, w, h, left, top, size, scale);
        texture = CFBridgingRelease(CGBitmapContextCreateImage(output));
        CGContextRelease(output);
    }
    CGContextRelease(tile);
    return texture;
}

static dispatch_queue_t yu_fullscreentranslate_glassQueue(void) {
    static dispatch_queue_t yu_fullscreentranslate_queue;
    static dispatch_once_t yu_fullscreentranslate_once;
    dispatch_once(&yu_fullscreentranslate_once, ^{
        yu_fullscreentranslate_queue = dispatch_queue_create("com.yu.fullscreentranslate.glass",
            dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    });
    return yu_fullscreentranslate_queue;
}


@implementation YuFullScreenTranslateGlass {
    UIImage *_yu_fullscreentranslate_image;
    CALayer *_yu_fullscreentranslate_texture;
    CGRect _yu_fullscreentranslate_backdrop;
    CGSize _yu_fullscreentranslate_size;
    CGFloat _yu_fullscreentranslate_scale;
    dispatch_block_t _yu_fullscreentranslate_job;
    NSUInteger _yu_fullscreentranslate_revision;
}

- (instancetype)initWithImage:(UIImage *)image {
    if ((self = [super initWithFrame:CGRectZero])) {
        _yu_fullscreentranslate_image = image;
        self.userInteractionEnabled = NO;
        self.isAccessibilityElement = NO;
        self.opaque = NO;
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor colorWithRed:.105 green:.105 blue:.135 alpha:1];
        _yu_fullscreentranslate_texture = [CALayer layer];
        _yu_fullscreentranslate_texture.actions = @{@"position": NSNull.null, @"bounds": NSNull.null,
            @"contents": NSNull.null, @"contentsScale": NSNull.null};
        [self.layer addSublayer:_yu_fullscreentranslate_texture];
        [NSNotificationCenter.defaultCenter addObserver:self
            selector:@selector(yu_fullscreentranslate_glassTransparencyChanged:)
            name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    }
    return self;
}

- (void)yu_fullscreentranslate_glassCancel {
    if (_yu_fullscreentranslate_job) dispatch_block_cancel(_yu_fullscreentranslate_job);
    _yu_fullscreentranslate_job = nil;
    _yu_fullscreentranslate_revision++;
    _yu_fullscreentranslate_scale = 0;
}

- (void)yu_fullscreentranslate_glassClear {
    [self yu_fullscreentranslate_glassCancel];
    _yu_fullscreentranslate_texture.contents = nil;
}

- (void)yu_fullscreentranslate_glassTransparencyChanged:(NSNotification *)note {
    [self yu_fullscreentranslate_glassClear];
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self setNeedsLayout];
    if (!self.window) [self yu_fullscreentranslate_glassClear];
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsLayout];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self yu_fullscreentranslate_glassCancel];
}

- (void)yu_fullscreentranslate_glassRequest:(CGRect)backdrop size:(CGSize)size scale:(CGFloat)scale {
    if (_yu_fullscreentranslate_scale == scale && CGSizeEqualToSize(_yu_fullscreentranslate_size, size) &&
        CGRectEqualToRect(_yu_fullscreentranslate_backdrop, backdrop)) return;

    // First attachment starts immediately; coalesce motion and discard stale completions.
    BOOL defer = _yu_fullscreentranslate_job || _yu_fullscreentranslate_texture.contents;
    [self yu_fullscreentranslate_glassCancel];
    _yu_fullscreentranslate_backdrop = backdrop;
    _yu_fullscreentranslate_size = size;
    _yu_fullscreentranslate_scale = scale;
    NSUInteger revision = _yu_fullscreentranslate_revision;
    UIImage *image = _yu_fullscreentranslate_image;
    __weak typeof(self) weakSelf = self;
    _yu_fullscreentranslate_job = dispatch_block_create(0, ^{
        @autoreleasepool {
            id texture = yu_fullscreentranslate_glassTexture(image, backdrop, size, scale);
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) view = weakSelf;
                if (!view || view->_yu_fullscreentranslate_revision != revision) return;
                view->_yu_fullscreentranslate_job = nil;
                if (view.window && !UIAccessibilityIsReduceTransparencyEnabled())
                    view->_yu_fullscreentranslate_texture.contents = texture;
            });
        }
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, defer ? 35 * NSEC_PER_MSEC : 0),
                   yu_fullscreentranslate_glassQueue(), _yu_fullscreentranslate_job);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    self.layer.cornerRadius = .5 * MIN(size.width, size.height);
    _yu_fullscreentranslate_texture.frame = self.bounds;
    UIWindow *window = self.window;
    CGFloat scale = window.screen.scale;
    CGSize source = _yu_fullscreentranslate_image.size;
    // Reject transient zero/oversized layouts before any allocation or conversion to int.
    if (!window || UIAccessibilityIsReduceTransparencyEnabled() || !_yu_fullscreentranslate_image.CGImage ||
        !(scale >= 1 && scale <= 4 && size.height >= 1 && size.width >= size.height &&
          size.width <= 1024 && size.height <= 256 && size.width * size.height * scale * scale <= 1000000 &&
          source.width > 0 && source.height > 0)) {
        [self yu_fullscreentranslate_glassClear];
        return;
    }

    // Match the centered aspect-fill freeze, including the unsafe areas. The
    // converted frame already includes every parent offset and safe-area inset.
    CGRect frame = [self convertRect:self.bounds toView:window];
    CGRect canvas = window.bounds;
    if (CGRectIsEmpty(frame) || !CGRectIntersectsRect(canvas, frame)) {
        [self yu_fullscreentranslate_glassClear];
        return;
    }
    CGFloat fit = MAX(canvas.size.width / source.width, canvas.size.height / source.height);
    CGFloat sx = size.width / frame.size.width, sy = size.height / frame.size.height;
    CGFloat w = source.width * fit, h = source.height * fit;
    CGFloat x = (CGRectGetMidX(canvas) - w * .5 - frame.origin.x) * sx;
    CGFloat y = (CGRectGetMidY(canvas) - h * .5 - frame.origin.y) * sy;
    CGRect backdrop = CGRectMake(round(x * scale) / scale, round(y * scale) / scale, w * sx, h * sy);
    if (!isfinite(backdrop.origin.x) || !isfinite(backdrop.origin.y) ||
        !isfinite(backdrop.size.width) || !isfinite(backdrop.size.height)) {
        [self yu_fullscreentranslate_glassClear];
        return;
    }
    _yu_fullscreentranslate_texture.contentsScale = scale;
    [self yu_fullscreentranslate_glassRequest:backdrop size:size scale:scale];
}

@end
