#pragma once

#import <UIKit/UIKit.h>

// One local OCR line, translated by Baidu's standard text API. Points are the
// exact original-image pixel-space corners (top-left origin), not screen points.
@interface YuFullScreenTranslateLine : NSObject
@property (nonatomic, copy) NSString *src;
@property (nonatomic, copy) NSString *dst;
@property (nonatomic, assign) BOOL translationAvailable;
@property (nonatomic, strong) NSArray<NSValue *> *points; // CGPoints in original image pixels
@end

// Full-screen overlay: original screenshot plus translated text boxes at their
// original bounds. The source toggle hides overlays to reveal the screenshot.
@interface YuFullScreenTranslateOverlayWindow : UIWindow
@property (nonatomic, copy) dispatch_block_t yu_fullscreentranslate_didFinish;
+ (instancetype)yu_fullscreentranslate_overlayWithScreenshot:(UIImage *)screenshot
                                                       lines:(NSArray<YuFullScreenTranslateLine *> *)lines;
- (void)yu_fullscreentranslate_show;
- (void)yu_fullscreentranslate_dismiss;
@end
