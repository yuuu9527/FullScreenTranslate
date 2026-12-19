#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>
#import "YuFullScreenTranslateContent.h"

static unsigned checks;
#define CHECK(value) do { checks++; if (!(value)) { \
    fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #value); abort(); \
} } while (0)
static CGRect VisionBox(CGFloat x, CGFloat y, CGFloat w, CGFloat h) {
    return CGRectMake(x, 1.0 - y - h, w, h);
}

// This is a native Foundation behavior fixture, not a UIKit rendering test.
@interface YuFullScreenTranslateFixtureLayer : NSObject
@property BOOL hidden;
@end
@implementation YuFullScreenTranslateFixtureLayer
@end
@interface YuFullScreenTranslateFixtureButton : NSObject
@property (copy) NSString *title;
- (void)setTitle:(NSString *)title forState:(NSUInteger)state;
@end
@implementation YuFullScreenTranslateFixtureButton
- (void)setTitle:(NSString *)title forState:(__unused NSUInteger)state { self.title = title; }
@end
#define UIControlStateNormal 0
@interface YuFullScreenTranslateLineView : NSObject
@property BOOL showsTranslation;
@property NSUInteger updates;
- (void)yu_fullscreentranslate_updateText;
@end
@implementation YuFullScreenTranslateLineView
- (void)yu_fullscreentranslate_updateText { self.updates++; }
@end
@interface YuFullScreenTranslateOverlayWindow : NSObject
@property (nonatomic, assign) BOOL showTranslationText;
@property (nonatomic, strong) YuFullScreenTranslateFixtureLayer *translationLayer;
@property (nonatomic, strong) YuFullScreenTranslateFixtureLayer *screenshotView;
@property (nonatomic, strong) YuFullScreenTranslateFixtureButton *translationToggleButton;
@property (nonatomic, copy) NSArray<YuFullScreenTranslateLineView *> *lineViews;
- (void)yu_fullscreentranslate_toggleText;
@end
@implementation YuFullScreenTranslateOverlayWindow
/* PRODUCTION_SOURCE_TOGGLE_INSERTED_HERE */
@end

static void TestStatusBarAndBody(void) {
    CGRect screen = CGRectMake(0, 0, 393, 852);
    CGRect frame = CGRectMake(0, 0, 393, 59);
    CGRect region = yu_fullscreentranslate_normalizedStatusBarRegion(frame, screen, NO);
    CHECK(fabs(region.size.width - 1) < 1e-8);
    CHECK(fabs(region.size.height - 59.0 / 852) < 1e-8);
    CHECK(yu_fullscreentranslate_shouldSkipOCRText(@"1.4MB V 13.7K", VisionBox(.25,.005,.40,.02), region));
    CHECK(yu_fullscreentranslate_shouldSkipOCRText(@"Carrier", VisionBox(.75,.035,.20,.02), region));
    CHECK(!yu_fullscreentranslate_shouldSkipOCRText(@"Notes", VisionBox(.05,.09,.50,.03), region));
    CHECK(!yu_fullscreentranslate_shouldSkipOCRText(@"iCloud", VisionBox(.05,.06,.50,.05), region));
    CHECK(!yu_fullscreentranslate_shouldSkipOCRText(@"Hello", VisionBox(.05,.04,.50,.10), region));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(frame,screen,YES)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectZero,screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectNull,screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectMake(0,0,100,59),screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectMake(0,12,393,59),screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectMake(0,0,393,120),screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(CGRectMake(0,0,NAN,20),screen,NO)));
    CHECK(CGRectIsNull(yu_fullscreentranslate_normalizedStatusBarRegion(frame,CGRectZero,NO)));
    CHECK(!yu_fullscreentranslate_shouldSkipOCRText(@"Fullscreen title",VisionBox(.1,.001,.5,.03),CGRectNull));
    CGRect landscape = yu_fullscreentranslate_normalizedStatusBarRegion(
        CGRectMake(0,0,852,20),CGRectMake(0,0,852,393),NO);
    CHECK(yu_fullscreentranslate_shouldSkipOCRText(@"Carrier",VisionBox(.01,.005,.2,.03),landscape));
    CHECK(!yu_fullscreentranslate_shouldSkipOCRText(@"Body",VisionBox(.01,.08,.2,.03),landscape));
    CGRect offset = yu_fullscreentranslate_normalizedStatusBarRegion(
        CGRectMake(10,20,393,59),CGRectMake(10,20,393,852),NO);
    CHECK(CGRectEqualToRect(region,offset));
}

static void TestTextEligibility(void) {
    CGRect body = VisionBox(.1,.3,.6,.03);
    for (NSString *text in @[@"", @"  \n ", @"02:09", @"81%", @"$3.99", @"１２３", @"١٢٣", @"↟ ◆ # –", @"👋🧪"]) {
        CHECK(yu_fullscreentranslate_shouldSkipOCRText(text,body,CGRectNull));
    }
    CHECK(yu_fullscreentranslate_shouldSkipOCRText(nil,body,CGRectNull));
    for (NSString *text in @[@"Hello", @"你好", @"こんにちは", @"안녕하세요", @"مرحبا", @"Привет", @"Chapter 2", @"iOS 16.1", @"100 MB"]) {
        CHECK(!yu_fullscreentranslate_shouldSkipOCRText(text,body,CGRectNull));
    }
    CHECK(!yu_fullscreentranslate_shouldOverlayText(@"iCloud",@"iCloud",YES));
    CHECK(!yu_fullscreentranslate_shouldOverlayText(@"  Hello\nworld ",@"Hello  world",YES));
    CHECK(!yu_fullscreentranslate_shouldOverlayText(@"Café",@"Cafe\u0301",YES));
    CHECK(!yu_fullscreentranslate_shouldOverlayText(@"Hello",@"你好",NO));
    CHECK(!yu_fullscreentranslate_shouldOverlayText(@"Hello",@" \n ",YES));
    CHECK(!yu_fullscreentranslate_shouldOverlayText(nil,@"你好",YES));
    CHECK(yu_fullscreentranslate_shouldOverlayText(@"Hello",@"你好",YES));
    CHECK(yu_fullscreentranslate_shouldOverlayText(@"hello",@"Hello",YES));
    CHECK(yu_fullscreentranslate_shouldOverlayText(@"Hello!",@"Hello?",YES));
    CHECK(yu_fullscreentranslate_shouldOverlayText(@"a b",@"ab",YES));
}

static void TestOriginalScreenshotToggle(void) {
    YuFullScreenTranslateOverlayWindow *overlay = [YuFullScreenTranslateOverlayWindow new];
    overlay.showTranslationText = YES;
    overlay.translationLayer = [YuFullScreenTranslateFixtureLayer new];
    overlay.screenshotView = [YuFullScreenTranslateFixtureLayer new];
    overlay.translationToggleButton = [YuFullScreenTranslateFixtureButton new];
    YuFullScreenTranslateLineView *line = [YuFullScreenTranslateLineView new];
    overlay.lineViews = @[line];
    id screenshot = overlay.screenshotView;
    [overlay yu_fullscreentranslate_toggleText];
    CHECK(!overlay.showTranslationText && overlay.translationLayer.hidden);
    CHECK(!overlay.screenshotView.hidden && overlay.screenshotView == screenshot);
    CHECK([overlay.translationToggleButton.title isEqualToString:@"显示译文"]);
    [overlay yu_fullscreentranslate_toggleText];
    CHECK(overlay.showTranslationText && !overlay.translationLayer.hidden);
    CHECK(line.showsTranslation && line.updates == 2);
    CHECK([overlay.translationToggleButton.title isEqualToString:@"显示原文"]);
    CHECK(!overlay.screenshotView.hidden && overlay.screenshotView == screenshot);
    overlay.lineViews = @[];
    for (int index = 0; index < 10; index++) {
        [overlay yu_fullscreentranslate_toggleText];
        CHECK(overlay.translationLayer.hidden);
        CHECK(!overlay.screenshotView.hidden && overlay.screenshotView == screenshot);
    }
}

int main(void) {
    @autoreleasepool {
        TestStatusBarAndBody();
        TestTextEligibility();
        TestOriginalScreenshotToggle();
        printf("PASS: content filtering and original screenshot toggle (%u checks)\n", checks);
    }
    return 0;
}
