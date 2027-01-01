#import "YuFullScreenTranslateService.h"
#import "YuFullScreenTranslateOverlay.h"
#import "YuFullScreenTranslatePicker.h"
#import "YuFullScreenTranslateScreenGuard.h"
#import "YuFullScreenTranslateLensController.h"
#import "YuFullScreenTranslateConfig.h"
#import "YuFullScreenTranslateContent.h"
#import <dlfcn.h>
#import <CommonCrypto/CommonDigest.h>
#import <Vision/Vision.h>
#import <ImageIO/ImageIO.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>

static NSString * const YuFullScreenTranslateBaiduTextURL = @"https://fanyi-api.baidu.com/api/trans/vip/translate";

@interface YuFullScreenTranslateService () <NSURLSessionTaskDelegate>
@property (nonatomic, assign) BOOL processing;
@property (nonatomic, strong) UIWindow *toolWindow;
@property (nonatomic, strong) YuFullScreenTranslateScreenGuard *screenGuard;
@property (nonatomic, strong) YuFullScreenTranslateService *worker;
@property (atomic, assign) BOOL cancelled;
@property (atomic, strong) NSURLSessionDataTask *activeTask;
@property (nonatomic, strong) UIWindow *hudWindow;
@property (nonatomic, strong) UIWindow *alertWindow;
@property (nonatomic, strong) YuFullScreenTranslateOverlayWindow *overlay;
- (void)yu_fullscreentranslate_sendTextQuery:(NSString *)query
                                       from:(NSString *)from
                                         to:(NSString *)to
                            signatureQuery:(NSString *)signatureQuery
                       allowCanonicalRetry:(BOOL)allowCanonicalRetry
                                 completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion;
@end

static UIWindowScene *yu_fullscreentranslate_activeScene(void) {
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

static UIWindow *yu_fullscreentranslate_makeWindow(CGRect frame) {
    UIWindowScene *scene = yu_fullscreentranslate_activeScene();
    return scene ? [[UIWindow alloc] initWithWindowScene:scene] : [[UIWindow alloc] initWithFrame:frame];
}

static NSString *yu_fullscreentranslate_cleanCredential(NSString *value) {
    if (![value isKindOfClass:[NSString class]]) return @"";
    NSMutableString *clean = [NSMutableString stringWithCapacity:value.length];
    NSCharacterSet *ignored = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    for (NSUInteger index = 0; index < value.length; index++) {
        unichar character = [value characterAtIndex:index];
        // Keys copied from a browser/password manager can contain a BOM or
        // zero-width space that is invisible in the secure preference cell.
        if ([ignored characterIsMember:character] || character == 0x200B || character == 0xFEFF) continue;
        [clean appendFormat:@"%C", character];
    }
    return clean;
}

@implementation YuFullScreenTranslateService

+ (instancetype)yu_fullscreentranslate_shared {
    static YuFullScreenTranslateService *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (void)yu_fullscreentranslate_handleTrigger {
    [self yu_fullscreentranslate_beginWithPicker:NO];
}

- (void)yu_fullscreentranslate_handlePicker {
    [self yu_fullscreentranslate_beginWithPicker:YES];
}

- (void)yu_fullscreentranslate_removeTool {
    UIViewController *vc = _toolWindow.rootViewController;
    if ([vc isKindOfClass:YuFullScreenTranslateLensController.class])
        [(YuFullScreenTranslateLensController *)vc yu_fullscreentranslate_invalidate];
    _toolWindow.hidden = YES;
    _toolWindow.rootViewController = nil;
    _toolWindow = nil;
}

- (void)yu_fullscreentranslate_endSession {
    _screenGuard = nil;
    _worker.cancelled = YES;
    [_worker.activeTask cancel];
    _worker = nil;
    _processing = NO;
    [self yu_fullscreentranslate_removeTool];
    [self yu_fullscreentranslate_hideHUD];
    _alertWindow.hidden = YES;
    _alertWindow.rootViewController = nil;
    _alertWindow = nil;
    _overlay.yu_fullscreentranslate_didFinish = nil;
    [_overlay yu_fullscreentranslate_dismiss];
    _overlay = nil;
}

- (BOOL)yu_fullscreentranslate_checkTranslation {
    YuFullScreenTranslateConfig *config = [YuFullScreenTranslateConfig yu_fullscreentranslate_shared];
    if (![config yu_fullscreentranslate_allowsBaiduTextTranslation]) {
        [self yu_fullscreentranslate_showAlert:@"隐私设置默认关闭网络发送。请到“设置 → 全屏翻译”开启“允许发送OCR文字到百度翻译”后再试。开启后仅将本地识别出的文字通过 HTTPS 发给百度；绝不上传截图或图像。"];
        return NO;
    }
    if (config.yu_fullscreentranslate_appId.length == 0 || config.yu_fullscreentranslate_secretKey.length == 0) {
        [self yu_fullscreentranslate_showAlert:@"请先在设置中填写百度翻译 App ID 和 Secret Key，并确认该凭证已开通“通用文本翻译 API（标准文本翻译）”权限；图片翻译权限不适用。"];
        return NO;
    }
    return YES;
}

- (void)yu_fullscreentranslate_beginWithPicker:(BOOL)picker {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self yu_fullscreentranslate_beginWithPicker:picker]; });
        return;
    }
    // One operation owns the display. Duplicate URLs cannot capture our own UI.
    if (_processing || _screenGuard || _toolWindow || _overlay || _alertWindow) return;
    __weak typeof(self) weakSelf = self;
    _screenGuard = [[YuFullScreenTranslateScreenGuard alloc] initWithInterruption:^{
        [weakSelf yu_fullscreentranslate_endSession];
    }];
    if (!_screenGuard) return;
    if (![[YuFullScreenTranslateConfig yu_fullscreentranslate_shared] yu_fullscreentranslate_isEnabled]) {
        [self yu_fullscreentranslate_showAlert:@"请先到“设置 → 全屏翻译”启用插件。"];
        return;
    }
    if (!picker && ![self yu_fullscreentranslate_checkTranslation]) return;
    UIImage *image = [self yu_fullscreentranslate_captureScreenshot];
    if (![_screenGuard yu_fullscreentranslate_canPresent]) { [self yu_fullscreentranslate_endSession]; return; }
    if (!image || (picker && fabs(image.size.width/image.size.height - UIScreen.mainScreen.bounds.size.width/UIScreen.mainScreen.bounds.size.height) > .04)) {
        [self yu_fullscreentranslate_finishWithError:@"无法取得方向匹配的全屏截图，请关闭其他浮层后重试。"];
        return;
    }
    // Snapshot UIKit geometry on the capture thread, before HUD/worker dispatch.
    // An absent/hidden/implausible frame disables geometric filtering, not OCR.
    UIWindowScene *scene = yu_fullscreentranslate_activeScene();
    UIStatusBarManager *statusManager = scene.statusBarManager;
    CGRect statusRegion = CGRectNull;
    CGRect screenBounds = UIScreen.mainScreen.bounds;
    CGFloat captureRatio = image.size.width / image.size.height;
    if (statusManager &&
        fabs(captureRatio - CGRectGetWidth(screenBounds) / MAX(CGRectGetHeight(screenBounds), 1.0)) < 0.01) {
        statusRegion = yu_fullscreentranslate_normalizedStatusBarRegion(
            statusManager.statusBarFrame, screenBounds, statusManager.isStatusBarHidden);
    }
    if (!picker) {
        [self yu_fullscreentranslate_startTranslation:image statusRegion:statusRegion];
        return;
    }
    _toolWindow = yu_fullscreentranslate_makeWindow(screenBounds);
    _toolWindow.frame = screenBounds;
    _toolWindow.windowLevel = UIWindowLevelStatusBar + 10;
    __weak UIWindow *owner = _toolWindow;
    _toolWindow.rootViewController = [[YuFullScreenTranslatePicker alloc] initWithImage:image
        selection:^(YuFullScreenTranslateChoice choice) {
            if (!owner || owner != weakSelf.toolWindow) return;
            [weakSelf yu_fullscreentranslate_choose:choice image:image statusRegion:statusRegion];
        }];
    _toolWindow.hidden = NO;
}

- (void)yu_fullscreentranslate_choose:(YuFullScreenTranslateChoice)choice image:(UIImage *)image statusRegion:(CGRect)statusRegion {
    if (![_screenGuard yu_fullscreentranslate_canPresent] ||
        ![[YuFullScreenTranslateConfig yu_fullscreentranslate_shared] yu_fullscreentranslate_isEnabled]) {
        [self yu_fullscreentranslate_endSession];
        return;
    }
    if (choice == YuFullScreenTranslateChoiceLens) {
        __weak typeof(self) weakSelf = self;
        __weak UIWindow *owner = _toolWindow;
        YuFullScreenTranslateLensController *lens = [[YuFullScreenTranslateLensController alloc]
            initWithImage:image onClose:^{
                if (owner && owner == weakSelf.toolWindow) [weakSelf yu_fullscreentranslate_endSession];
            }];
        if (!lens) { [self yu_fullscreentranslate_endSession]; return; }
        _toolWindow.rootViewController = lens;
        return;
    }
    if (choice != YuFullScreenTranslateChoiceTranslate) { [self yu_fullscreentranslate_endSession]; return; }
    [self yu_fullscreentranslate_removeTool];
    if (![self yu_fullscreentranslate_checkTranslation]) return;
    [self yu_fullscreentranslate_startTranslation:image statusRegion:statusRegion];
}

- (void)yu_fullscreentranslate_startTranslation:(UIImage *)image statusRegion:(CGRect)statusRegion {
    _processing = YES;
    // Isolate pending OCR and requests from any later picker session.
    YuFullScreenTranslateService *job = [YuFullScreenTranslateService new];
    _worker = job;
    [self yu_fullscreentranslate_showHUD:@"正在识别屏幕文字..."];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @try {
            if (job.cancelled) return;
            [job yu_fullscreentranslate_recognizeAndTranslateImage:image
                                                             statusRegion:statusRegion
                                                                 progress:^(NSString *message) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.worker == job && weakSelf.processing && !job.cancelled) {
                        [weakSelf yu_fullscreentranslate_showHUD:message];
                    }
                });
            }
                                                              completion:^(NSArray<YuFullScreenTranslateLine *> *lines, NSString *errorMessage) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (weakSelf.worker != job || job.cancelled) return;
                    if (![weakSelf.screenGuard yu_fullscreentranslate_canPresent]) { [weakSelf yu_fullscreentranslate_endSession]; return; }
                    weakSelf.worker = nil;
                    [weakSelf yu_fullscreentranslate_hideHUD];
                    weakSelf.processing = NO;

                    BOOL hasTranslatedLines = NO;
                    for (YuFullScreenTranslateLine *line in lines) {
                        if (line.translationAvailable) {
                            hasTranslatedLines = YES;
                            break;
                        }
                    }
                    if (errorMessage && !hasTranslatedLines) {
                        [weakSelf yu_fullscreentranslate_showAlert:errorMessage];
                        return;
                    }
                    if (!lines) {
                        [weakSelf yu_fullscreentranslate_showAlert:errorMessage ?: @"无法解析翻译结果"];
                        return;
                    }

                    _overlay = [YuFullScreenTranslateOverlayWindow
                        yu_fullscreentranslate_overlayWithScreenshot:image
                                                                lines:lines];
                    _overlay.yu_fullscreentranslate_didFinish = ^{ [weakSelf yu_fullscreentranslate_endSession]; };
                    [_overlay yu_fullscreentranslate_show];

                    if (errorMessage) {
                        [weakSelf yu_fullscreentranslate_showAlert:[NSString stringWithFormat:
                            @"部分译文已经显示，其余内容未完成：%@", errorMessage]];
                        return;
                    }

                    BOOL hasPartialTranslations = NO;
                    for (YuFullScreenTranslateLine *line in lines) {
                        if (!line.translationAvailable) {
                            hasPartialTranslations = YES;
                            break;
                        }
                    }
                    if (hasPartialTranslations) {
                        [weakSelf yu_fullscreentranslate_showAlert:
                            @"部分OCR文字未能与百度返回的原文安全匹配；这些行已保留原文显示，没有按数组顺序猜测对应关系。"];
                    }
                });
            }];
        } @catch (NSException *exception) {
            NSString *reason = exception.reason ?: @"未知异常";
            dispatch_async(dispatch_get_main_queue(), ^{
                if (weakSelf.worker != job || job.cancelled) return;
                weakSelf.worker = nil;
                [weakSelf yu_fullscreentranslate_finishWithError:[NSString stringWithFormat:
                    @"Vision 本地识别异常，已中止覆盖层：%@", reason]];
            });
        }
    });
}

#pragma mark - Screenshot

- (UIImage *)yu_fullscreentranslate_captureScreenshot {
    // Use the same display-capture entry point already exercised by the
    // companion SpringBoard tweak. Avoid guessing private Objective-C classes
    // and selectors: a mismatch there can terminate SpringBoard itself.
    UIImage *(*captureDisplay)(void) = (UIImage *(*)(void))dlsym(RTLD_DEFAULT, "_UICreateScreenUIImage");
    if (!captureDisplay) {
        return nil;
    }

    UIImage *image = nil;
    @try {
        image = captureDisplay();
    } @catch (__unused NSException *exception) {
        return nil;
    }

    if (![image isKindOfClass:[UIImage class]] || !image.CGImage ||
        !isfinite(image.size.width) || !isfinite(image.size.height) ||
        image.size.width <= 0 || image.size.height <= 0) {
        return nil;
    }

    CGRect screen = UIScreen.mainScreen.bounds;
    CGFloat screenWidth = screen.size.width;
    CGFloat screenHeight = screen.size.height;
    CGFloat imageWidth = image.size.width;
    CGFloat imageHeight = image.size.height;
    if (!isfinite(screenWidth) || !isfinite(screenHeight) || screenWidth <= 0 || screenHeight <= 0) {
        return nil;
    }
    CGFloat screenRatio = screenWidth / screenHeight;
    CGFloat imageRatio = imageWidth / imageHeight;
    CGFloat inverseImageRatio = imageHeight / imageWidth;
    if (!isfinite(imageRatio) || !isfinite(inverseImageRatio) ||
        (fabs(imageRatio - screenRatio) > 0.06 && fabs(inverseImageRatio - screenRatio) > 0.06)) {
        return nil;
    }
    return image;
}

#pragma mark - On-device Vision OCR and Baidu text API

- (UIImage *)yu_fullscreentranslate_visionImageFromImage:(UIImage *)image {
    CGImageRef source = image.CGImage;
    if (!source) return nil;

    size_t sourceWidth = CGImageGetWidth(source);
    size_t sourceHeight = CGImageGetHeight(source);
    if (sourceWidth == 0 || sourceHeight == 0) return nil;

    // _UICreateScreenUIImage may return a wide-gamut or high-resolution image
    // that Vision 16.x rejects with the opaque "Error computing NN outputs."
    // Feed Vision a bounded, standard 8-bit premultiplied-RGB image instead.
    const CGFloat maxDimension = 2048.0;
    CGFloat scale = MIN(1.0, maxDimension / MAX((CGFloat)sourceWidth, (CGFloat)sourceHeight));
    size_t width = MAX((size_t)1, (size_t)llround((CGFloat)sourceWidth * scale));
    size_t height = MAX((size_t)1, (size_t)llround((CGFloat)sourceHeight * scale));

    CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!colorSpace) return nil;
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, width * 4,
        colorSpace, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!context) return nil;

    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextSetShouldAntialias(context, false);
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), source);
    CGImageRef normalized = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    if (!normalized) return nil;

    UIImage *result = [UIImage imageWithCGImage:normalized scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(normalized);
    return result;
}

- (BOOL)yu_fullscreentranslate_performOCROnImage:(UIImage *)image
                                      languages:(NSArray<NSString *> *)languages
                                   recognitionLevel:(VNRequestTextRecognitionLevel)level
                                     observations:(NSArray<VNRecognizedTextObservation *> **)observations
                                            error:(NSError **)error {
    VNRecognizeTextRequest *request = [[VNRecognizeTextRequest alloc] init];
    request.recognitionLevel = level;
    request.usesLanguageCorrection = (level == VNRequestTextRecognitionLevelAccurate);
    if (languages.count > 0) {
        NSError *supportedError = nil;
        NSArray<NSString *> *supported = [request supportedRecognitionLanguagesAndReturnError:&supportedError];
        if (supported.count > 0) {
            NSMutableArray<NSString *> *available = [NSMutableArray array];
            for (NSString *language in languages) {
                if ([supported containsObject:language]) [available addObject:language];
            }
            if (available.count == 0) {
                if (error) *error = supportedError ?: [NSError errorWithDomain:@"com.yu.fullscreentranslate.ocr"
                    code:1 userInfo:@{NSLocalizedDescriptionKey: @"当前 Vision 版本不支持所选识别语言"}];
                if (observations) *observations = @[];
                return NO;
            }
            request.recognitionLanguages = available;
        } else if (supportedError) {
            if (error) *error = supportedError;
            if (observations) *observations = @[];
            return NO;
        } else {
            request.recognitionLanguages = languages;
        }
    }

    CGImagePropertyOrientation orientation = kCGImagePropertyOrientationUp;
    switch (image.imageOrientation) {
        case UIImageOrientationDown: orientation = kCGImagePropertyOrientationDown; break;
        case UIImageOrientationLeft: orientation = kCGImagePropertyOrientationLeft; break;
        case UIImageOrientationRight: orientation = kCGImagePropertyOrientationRight; break;
        case UIImageOrientationUpMirrored: orientation = kCGImagePropertyOrientationUpMirrored; break;
        case UIImageOrientationDownMirrored: orientation = kCGImagePropertyOrientationDownMirrored; break;
        case UIImageOrientationLeftMirrored: orientation = kCGImagePropertyOrientationLeftMirrored; break;
        case UIImageOrientationRightMirrored: orientation = kCGImagePropertyOrientationRightMirrored; break;
        case UIImageOrientationUp: default: orientation = kCGImagePropertyOrientationUp; break;
    }

    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:image.CGImage
                                                                            orientation:orientation
                                                                                options:@{}];
    BOOL success = [handler performRequests:@[request] error:error];
    NSArray *results = [request.results isKindOfClass:[NSArray class]] ? request.results : @[];
    if (observations) *observations = results;
    return success;
}

- (NSArray<NSString *> *)yu_fullscreentranslate_ocrLanguagesForDirection:(NSInteger)direction {
    switch (direction) {
        case 1: return @[@"zh-Hans"];
        case 2: return @[@"en-US"];
        case 3: return @[@"ja-JP"];
        case 4: return @[@"ko-KR"];
        default: return @[@"zh-Hans", @"en-US", @"ja-JP", @"ko-KR"];
    }
}

- (void)yu_fullscreentranslate_recognizeAndTranslateImage:(UIImage *)image
                                            statusRegion:(CGRect)statusRegion
                                                progress:(void (^)(NSString *))progress
                                              completion:(void (^)(NSArray<YuFullScreenTranslateLine *> *, NSString *))completion {
    UIImage *visionImage = [self yu_fullscreentranslate_visionImageFromImage:image];
    if (!visionImage || !visionImage.CGImage) {
        completion(nil, @"无法将屏幕图像转换为 Vision 可处理的标准格式；没有发送任何数据。");
        return;
    }

    YuFullScreenTranslateConfig *config = [YuFullScreenTranslateConfig yu_fullscreentranslate_shared];
    NSArray<NSString *> *languages = [self yu_fullscreentranslate_ocrLanguagesForDirection:config.yu_fullscreentranslate_translateDirection];
    NSArray<VNRecognizedTextObservation *> *observations = nil;
    NSError *visionError = nil;

    // Try the high-quality path first. Older Vision revisions can fail on the
    // original display image or on a mixed-language model bundle.
    BOOL recognized = [self yu_fullscreentranslate_performOCROnImage:visionImage
                                                           languages:languages
                                                        recognitionLevel:VNRequestTextRecognitionLevelAccurate
                                                          observations:&observations
                                                                 error:&visionError];
    if (!recognized || observations.count == 0) {
        NSError *fastError = nil;
        NSArray<VNRecognizedTextObservation *> *fastObservations = nil;
        BOOL fastRecognized = [self yu_fullscreentranslate_performOCROnImage:visionImage
                                                                    languages:languages
                                                                 recognitionLevel:VNRequestTextRecognitionLevelFast
                                                                   observations:&fastObservations
                                                                          error:&fastError];
        if (fastRecognized && fastObservations.count > 0) {
            observations = fastObservations;
            recognized = YES;
            visionError = nil;
        } else if (fastError) {
            visionError = fastError;
        }
    }

    // If the mixed-language model still fails, retry one language at a time.
    // This avoids a Vision 16.x NN failure caused by an unavailable model while
    // retaining useful OCR for screens that contain more than one language.
    if (!recognized || observations.count == 0) {
        NSArray<VNRecognizedTextObservation *> *best = nil;
        for (NSString *language in languages) {
            NSError *singleError = nil;
            NSArray<VNRecognizedTextObservation *> *single = nil;
            BOOL singleRecognized = [self yu_fullscreentranslate_performOCROnImage:visionImage
                                                                           languages:@[language]
                                                                        recognitionLevel:VNRequestTextRecognitionLevelFast
                                                                          observations:&single
                                                                                 error:&singleError];
            if (singleRecognized && single.count > (best ?: @[]).count) best = single;
            if (!best && singleError) visionError = singleError;
        }
        if (best.count > 0) {
            observations = best;
            recognized = YES;
            visionError = nil;
        }
    }

    if (observations.count == 0) {
        if (visionError) {
            completion(nil, [NSString stringWithFormat:@"Apple Vision 本地文字识别失败：%@",
                visionError.localizedDescription ?: @"未知错误"]);
        } else {
            completion(nil, @"Apple Vision 未在当前屏幕识别到可翻译文字；没有发送任何数据。");
        }
        return;
    }

    NSArray<VNRecognizedTextObservation *> *ordered = [observations sortedArrayUsingComparator:^NSComparisonResult(VNRecognizedTextObservation *a, VNRecognizedTextObservation *b) {
        CGRect ba = a.boundingBox, bb = b.boundingBox;
        CGFloat verticalTolerance = MAX(ba.size.height, bb.size.height) * 0.5;
        if (fabs(CGRectGetMidY(ba) - CGRectGetMidY(bb)) > verticalTolerance) {
            return CGRectGetMidY(ba) > CGRectGetMidY(bb) ? NSOrderedAscending : NSOrderedDescending;
        }
        return CGRectGetMinX(ba) < CGRectGetMinX(bb) ? NSOrderedAscending : (CGRectGetMinX(ba) > CGRectGetMinX(bb) ? NSOrderedDescending : NSOrderedSame);
    }];

    // Coordinates remain relative to the original screenshot, not the bounded
    // copy passed to Vision; normalized Vision boxes are therefore scaled back.
    CGFloat pixelWidth = image.size.width * MAX(image.scale, 1.0);
    CGFloat pixelHeight = image.size.height * MAX(image.scale, 1.0);
    NSMutableArray<YuFullScreenTranslateLine *> *lines = [NSMutableArray array];
    for (VNRecognizedTextObservation *observation in ordered) {
        VNRecognizedText *candidate = [[observation topCandidates:1] firstObject];
        NSString *text = [candidate.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (text.length == 0) continue;

        CGRect box = observation.boundingBox;
        // Drop status-strip noise and number/symbol-only lines before any API request.
        if (yu_fullscreentranslate_shouldSkipOCRText(text, box, statusRegion)) continue;
        CGFloat left = MIN(MAX(CGRectGetMinX(box), 0), 1) * pixelWidth;
        CGFloat right = MIN(MAX(CGRectGetMaxX(box), 0), 1) * pixelWidth;
        CGFloat top = (1.0 - MIN(MAX(CGRectGetMaxY(box), 0), 1)) * pixelHeight;
        CGFloat bottom = (1.0 - MIN(MAX(CGRectGetMinY(box), 0), 1)) * pixelHeight;
        YuFullScreenTranslateLine *line = [[YuFullScreenTranslateLine alloc] init];
        line.src = text;
        line.dst = @"";
        line.translationAvailable = NO;
        line.points = @[
            [NSValue valueWithCGPoint:CGPointMake(left, top)],
            [NSValue valueWithCGPoint:CGPointMake(right, top)],
            [NSValue valueWithCGPoint:CGPointMake(right, bottom)],
            [NSValue valueWithCGPoint:CGPointMake(left, bottom)]
        ];
        [lines addObject:line];
    }
    if (lines.count == 0) {
        // Nothing eligible after filtering: no request and no spurious failure popup.
        completion(@[], nil);
        return;
    }

    if (progress) {
        progress([NSString stringWithFormat:@"已识别 %lu 行，正在联网翻译...", (unsigned long)lines.count]);
    }
    NSArray<NSString *> *pair = [self yu_fullscreentranslate_languagePairForDirection:config.yu_fullscreentranslate_translateDirection];
    [self yu_fullscreentranslate_translateLines:lines index:0 from:pair[0] to:pair[1] completion:completion];
}

- (NSArray<NSString *> *)yu_fullscreentranslate_languagePairForDirection:(NSInteger)direction {
    switch (direction) {
        case 1: return @[@"zh", @"en"];
        case 2: return @[@"en", @"zh"];
        case 3: return @[@"jp", @"zh"];
        case 4: return @[@"kor", @"zh"];
        default: return @[@"auto", @"zh"];
    }
}

// Baidu documents newline-separated q values as independent results. Keep
// chunks under the recommended request size and correlate every result by src,
// never by response-array order (which the API does not promise).
- (void)yu_fullscreentranslate_translateLines:(NSArray<YuFullScreenTranslateLine *> *)lines
                                        index:(NSUInteger)index
                                         from:(NSString *)from
                                           to:(NSString *)to
                                   completion:(void (^)(NSArray<YuFullScreenTranslateLine *> *, NSString *))completion {
    if (index >= lines.count) {
        completion(lines, nil);
        return;
    }

    NSMutableArray<YuFullScreenTranslateLine *> *group = [NSMutableArray array];
    NSMutableString *query = [NSMutableString string];
    NSUInteger cursor = index;
    while (cursor < lines.count) {
        NSString *text = lines[cursor].src ?: @"";
        NSString *candidate = query.length == 0 ? text : [NSString stringWithFormat:@"%@\n%@", query, text];
        NSData *candidateData = [candidate dataUsingEncoding:NSUTF8StringEncoding];
        if (candidate.length > 1900 || candidateData.length > 5800) {
            if (group.count == 0) {
                completion(lines, @"单条OCR文字超过百度通用文本翻译单次请求限制；未发送该条文字，也未上传截图。");
                return;
            }
            break;
        }
        [group addObject:lines[cursor]];
        [query setString:candidate];
        cursor++;
    }

    __weak typeof(self) weakSelf = self;
    [self yu_fullscreentranslate_sendTextQuery:query from:from to:to completion:^(NSArray<NSDictionary *> *results, NSString *errorMessage) {
        if (errorMessage) {
            completion(lines, errorMessage);
            return;
        }
        NSMutableDictionary<NSString *, NSMutableArray<YuFullScreenTranslateLine *> *> *pendingBySource = [NSMutableDictionary dictionary];
        for (YuFullScreenTranslateLine *line in group) {
            NSString *key = [weakSelf yu_fullscreentranslate_sourceMatchKey:line.src];
            if (key.length == 0) continue;
            if (!pendingBySource[key]) pendingBySource[key] = [NSMutableArray array];
            [pendingBySource[key] addObject:line];
        }
        for (NSDictionary *result in results) {
            NSString *source = [result[@"src"] isKindOfClass:[NSString class]] ? result[@"src"] : @"";
            NSString *translated = [result[@"dst"] isKindOfClass:[NSString class]] ? result[@"dst"] : @"";
            NSString *key = [weakSelf yu_fullscreentranslate_sourceMatchKey:source];
            NSMutableArray<YuFullScreenTranslateLine *> *matches = key.length ? pendingBySource[key] : nil;
            if (matches.count == 0) continue;
            YuFullScreenTranslateLine *line = matches.firstObject;
            [matches removeObjectAtIndex:0];
            if (translated.length > 0) {
                line.dst = translated;
                line.translationAvailable = YES;
            }
        }
        // Unmatched lines deliberately remain visible as source text in the UI.
        [weakSelf yu_fullscreentranslate_translateLines:lines index:cursor from:from to:to completion:completion];
    }];
}

- (NSString *)yu_fullscreentranslate_sourceMatchKey:(NSString *)source {
    if (![source isKindOfClass:[NSString class]]) return @"";
    NSArray<NSString *> *parts = [source componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray<NSString *> *nonempty = [NSMutableArray array];
    for (NSString *part in parts) if (part.length > 0) [nonempty addObject:part];
    return [nonempty componentsJoinedByString:@" "];
}

- (NSString *)yu_fullscreentranslate_formEncode:(NSString *)value {
    NSMutableCharacterSet *allowed = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"] mutableCopy];
    return [value stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: @"";
}

- (void)URLSession:(NSURLSession *)session
              task:(NSURLSessionTask *)task
willPerformHTTPRedirection:(NSHTTPURLResponse *)response
        newRequest:(NSURLRequest *)request
 completionHandler:(void (^)(NSURLRequest * _Nullable))completionHandler {
    (void)session;
    (void)task;
    (void)response;
    NSURL *url = request.URL;
    BOOL sameSecureHost = [url.scheme.lowercaseString isEqualToString:@"https"] &&
        [url.host.lowercaseString isEqualToString:@"fanyi-api.baidu.com"];
    completionHandler(sameSecureHost ? request : nil);
}

- (NSString *)yu_fullscreentranslate_signatureQueryForText:(NSString *)query {
    if (![query isKindOfClass:[NSString class]] || query.length <= 20) return query ?: @"";
    NSString *prefix = [query substringToIndex:10];
    NSString *suffix = [query substringFromIndex:query.length - 10];
    // Baidu's documented long-query form is used as an optional 54001 retry.
    return [NSString stringWithFormat:@"%@%lu%@", prefix, (unsigned long)query.length, suffix];
}

- (BOOL)yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:(NSString *)query errorCode:(NSInteger)errorCode {
    if (errorCode != 54001 || ![query isKindOfClass:[NSString class]] || query.length <= 20) return NO;
    return ![[self yu_fullscreentranslate_signatureQueryForText:query] isEqualToString:query];
}

- (void)yu_fullscreentranslate_sendTextQuery:(NSString *)query
                                       from:(NSString *)from
                                         to:(NSString *)to
                                 completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    NSString *rawQuery = [query isKindOfClass:[NSString class]] ? query : @"";
    // Match the supplied working TrollTranslate implementation first: it signs
    // the complete newline-joined q. If Baidu rejects a long q with 54001,
    // retry once using the documented first10+length+last10 form.
    [self yu_fullscreentranslate_sendTextQuery:rawQuery
                                          from:from
                                            to:to
                                   signatureQuery:rawQuery
                              allowCanonicalRetry:YES
                                        completion:completion];
}

- (void)yu_fullscreentranslate_sendTextQuery:(NSString *)query
                                       from:(NSString *)from
                                         to:(NSString *)to
                            signatureQuery:(NSString *)signatureQuery
                       allowCanonicalRetry:(BOOL)allowCanonicalRetry
                                 completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    YuFullScreenTranslateConfig *config = [YuFullScreenTranslateConfig yu_fullscreentranslate_shared];
    NSString *appId = yu_fullscreentranslate_cleanCredential(config.yu_fullscreentranslate_appId);
    NSString *secretKey = yu_fullscreentranslate_cleanCredential(config.yu_fullscreentranslate_secretKey);
    if (![config yu_fullscreentranslate_allowsBaiduTextTranslation]) {
        completion(nil, @"文字上传许可已关闭；已阻止百度请求，屏幕截图仍不会上传。");
        return;
    }
    if (appId.length == 0 || secretKey.length == 0) {
        completion(nil, @"缺少百度翻译 App ID 或 Secret Key。请在百度控制台开通通用文本翻译 API（标准文本翻译）；图片翻译权限不适用。");
        return;
    }

    NSString *salt = [NSString stringWithFormat:@"%u", arc4random_uniform(900000) + 100000];
    NSString *signInput = [NSString stringWithFormat:@"%@%@%@%@", appId, signatureQuery ?: @"", salt, secretKey];
    NSString *sign = [self yu_fullscreentranslate_md5HexOfString:signInput];
    NSString *bodyString = [NSString stringWithFormat:@"q=%@&from=%@&to=%@&appid=%@&salt=%@&sign=%@",
        [self yu_fullscreentranslate_formEncode:query],
        [self yu_fullscreentranslate_formEncode:from],
        [self yu_fullscreentranslate_formEncode:to],
        [self yu_fullscreentranslate_formEncode:appId],
        [self yu_fullscreentranslate_formEncode:salt],
        [self yu_fullscreentranslate_formEncode:sign]];
    NSURL *url = [NSURL URLWithString:YuFullScreenTranslateBaiduTextURL];
    if (!url || ![url.scheme.lowercaseString isEqualToString:@"https"]) {
        completion(nil, @"百度翻译安全连接地址无效；已阻止网络请求。");
        return;
    }

    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0];
    request.HTTPMethod = @"POST";
    [request setValue:@"application/x-www-form-urlencoded; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [bodyString dataUsingEncoding:NSUTF8StringEncoding];
    NSURLSessionConfiguration *sessionConfig = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    sessionConfig.timeoutIntervalForRequest = 30.0;
    sessionConfig.timeoutIntervalForResource = 45.0;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:sessionConfig delegate:self delegateQueue:nil];
    NSURLSessionDataTask *task = [session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (error) {
            NSString *message = error.code == NSURLErrorTimedOut ? @"百度翻译请求超时（30秒）。请稍后重试。" : [NSString stringWithFormat:@"百度 HTTPS 连接失败：%@", error.localizedDescription ?: @"未知网络错误"];
            completion(nil, message);
            [session finishTasksAndInvalidate];
            return;
        }
        if (![response isKindOfClass:[NSHTTPURLResponse class]]) {
            completion(nil, @"百度翻译未返回有效的HTTP状态；没有改用图片上传。");
            [session finishTasksAndInvalidate];
            return;
        }
        NSURL *responseURL = response.URL;
        if (![responseURL.scheme.lowercaseString isEqualToString:@"https"] ||
            ![responseURL.host.lowercaseString isEqualToString:@"fanyi-api.baidu.com"]) {
            completion(nil, @"翻译 API 重定向目标不在受信 HTTPS 域名；已拒绝该响应。");
            [session finishTasksAndInvalidate];
            return;
        }
        NSInteger status = ((NSHTTPURLResponse *)response).statusCode;
        if (status < 200 || status >= 300) {
            completion(nil, [NSString stringWithFormat:@"百度翻译HTTP状态异常：%ld。请检查网络或稍后重试。", (long)status]);
            [session finishTasksAndInvalidate];
            return;
        }

        if (allowCanonicalRetry && data.length > 0) {
            NSError *jsonError = nil;
            id responseObject = [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError];
            id rawCode = [responseObject isKindOfClass:[NSDictionary class]] ? responseObject[@"error_code"] : nil;
            NSInteger errorCode = [rawCode respondsToSelector:@selector(integerValue)] ? [rawCode integerValue] : 0;
            if ([self yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:query errorCode:errorCode]) {
                NSString *canonicalQuery = [self yu_fullscreentranslate_signatureQueryForText:query];
                [session finishTasksAndInvalidate];
                [self yu_fullscreentranslate_sendTextQuery:query
                                                       from:from
                                                         to:to
                                            signatureQuery:canonicalQuery
                                       allowCanonicalRetry:NO
                                                 completion:^(NSArray<NSDictionary *> *retryResults, NSString *retryError) {
                    if (retryError.length > 0) {
                        completion(nil, [retryError stringByAppendingString:@"（已按长文本签名规范重试一次）"]);
                    } else {
                        completion(retryResults, nil);
                    }
                }];
                return;
            }
        }

        [self yu_fullscreentranslate_parseTextResponse:data completion:^(NSArray<NSDictionary *> *results, NSString *parseError) {
            completion(results, parseError);
            [session finishTasksAndInvalidate];
        }];
    }];
    self.activeTask = task;
    if (self.cancelled) { [task cancel]; [session invalidateAndCancel]; return; }
    [task resume];
}

- (void)yu_fullscreentranslate_parseTextResponse:(NSData *)data completion:(void (^)(NSArray<NSDictionary *> *, NSString *))completion {
    NSError *jsonError = nil;
    id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&jsonError] : nil;
    if (![json isKindOfClass:[NSDictionary class]]) {
        completion(nil, [NSString stringWithFormat:@"百度翻译响应不是有效JSON：%@", jsonError.localizedDescription ?: @"响应为空或格式不支持"]);
        return;
    }
    NSDictionary *object = (NSDictionary *)json;
    id rawCode = object[@"error_code"];
    NSInteger code = [rawCode respondsToSelector:@selector(integerValue)] ? [rawCode integerValue] : 0;
    if (code != 0 && code != 52000) {
        NSString *detail = [object[@"error_msg"] isKindOfClass:[NSString class]] ? object[@"error_msg"] : @"未知百度API错误";
        NSString *scopeHint = (code == 52003 || code == 58002) ? @"；请确认百度控制台已开通通用文本翻译API（标准文本翻译），图片翻译权限不能替代" : @"";
        if (code == 54001) {
            detail = [NSString stringWithFormat:@"%@（已读取 App ID %lu 字符、Secret Key %lu 字符；密钥内容不会显示）",
                detail, (unsigned long)yu_fullscreentranslate_cleanCredential([YuFullScreenTranslateConfig yu_fullscreentranslate_shared].yu_fullscreentranslate_appId).length,
                (unsigned long)yu_fullscreentranslate_cleanCredential([YuFullScreenTranslateConfig yu_fullscreentranslate_shared].yu_fullscreentranslate_secretKey).length];
        }
        completion(nil, [NSString stringWithFormat:@"百度通用文本翻译API错误 %@：%@%@", rawCode ?: @"未知", detail, scopeHint]);
        return;
    }
    NSArray *rawResults = [object[@"trans_result"] isKindOfClass:[NSArray class]] ? object[@"trans_result"] : nil;
    if (!rawResults) {
        completion(nil, @"百度响应缺少 trans_result；没有使用任何图片翻译回退。");
        return;
    }
    NSMutableArray<NSDictionary *> *results = [NSMutableArray array];
    for (id item in rawResults) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSString *src = [item[@"src"] isKindOfClass:[NSString class]] ? item[@"src"] : nil;
        NSString *dst = [item[@"dst"] isKindOfClass:[NSString class]] ? item[@"dst"] : nil;
        if (src && dst) [results addObject:@{@"src": src, @"dst": dst}];
    }
    completion(results, nil);
}

#pragma mark - MD5

- (NSString *)yu_fullscreentranslate_md5HexOfData:(NSData *)data {
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_MD5(data.bytes, (CC_LONG)data.length, digest);
#pragma clang diagnostic pop
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
        [hex appendFormat:@"%02x", digest[i]];
    }
    return hex;
}

- (NSString *)yu_fullscreentranslate_md5HexOfString:(NSString *)string {
    return [self yu_fullscreentranslate_md5HexOfData:[string dataUsingEncoding:NSUTF8StringEncoding]];
}

#pragma mark - HUD / alerts

- (void)yu_fullscreentranslate_showHUD:(NSString *)message {
    [self yu_fullscreentranslate_hideHUD];
    CGRect bounds = [UIScreen mainScreen].bounds;
    _hudWindow = yu_fullscreentranslate_makeWindow(bounds);
    _hudWindow.windowLevel = UIWindowLevelStatusBar + 30;
    _hudWindow.backgroundColor = [UIColor clearColor];
    _hudWindow.hidden = NO;
    UIViewController *host = [[UIViewController alloc] init];
    host.view.frame = bounds;
    _hudWindow.rootViewController = host;
    [_hudWindow makeKeyAndVisible];

    UIView *backdrop = [[UIView alloc] initWithFrame:CGRectMake(0, 0, bounds.size.width, bounds.size.height)];
    backdrop.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    backdrop.userInteractionEnabled = YES;
    [host.view addSubview:backdrop];

    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 240, 130)];
    box.center = CGPointMake(bounds.size.width / 2, bounds.size.height / 2);
    box.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.9];
    box.layer.cornerRadius = 16;
    [host.view addSubview:box];

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    spinner.color = [UIColor whiteColor];
    spinner.center = CGPointMake(120, 38);
    [spinner startAnimating];
    [box addSubview:spinner];

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(12, 72, 216, 48)];
    label.text = message;
    label.textColor = [UIColor whiteColor];
    label.font = [UIFont systemFontOfSize:14];
    label.numberOfLines = 2;
    label.textAlignment = NSTextAlignmentCenter;
    [box addSubview:label];
}

- (void)yu_fullscreentranslate_hideHUD {
    _hudWindow.hidden = YES;
    _hudWindow.rootViewController = nil;
    _hudWindow = nil;
}

- (void)yu_fullscreentranslate_showAlert:(NSString *)message {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf yu_fullscreentranslate_showAlert:message];
        });
        return;
    }

    self.alertWindow.hidden = YES;
    self.alertWindow.rootViewController = nil;
    self.alertWindow = yu_fullscreentranslate_makeWindow([UIScreen mainScreen].bounds);
    self.alertWindow.windowLevel = UIWindowLevelAlert;
    UIViewController *host = [[UIViewController alloc] init];
    host.view.backgroundColor = UIColor.clearColor;
    self.alertWindow.rootViewController = host;
    [self.alertWindow makeKeyAndVisible];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"全屏翻译"
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        weakSelf.alertWindow.hidden = YES;
        weakSelf.alertWindow.rootViewController = nil;
        weakSelf.alertWindow = nil;
        if (!weakSelf.overlay && !weakSelf.processing) [weakSelf yu_fullscreentranslate_endSession];
    }]];
    [host presentViewController:alert animated:YES completion:nil];
}

- (void)yu_fullscreentranslate_finishWithError:(NSString *)message {
    [self yu_fullscreentranslate_hideHUD];
    _processing = NO;
    [self yu_fullscreentranslate_showAlert:message];
}

@end
