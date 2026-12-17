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

// Full-screen overlay: dimmed screenshot plus translated lines placed at their
// original bounding boxes. Tap a line to toggle source/translation.
@interface YuFullScreenTranslateOverlayWindow : UIWindow
+ (instancetype)yu_fullscreentranslate_overlayWithScreenshot:(UIImage *)screenshot
                                                       lines:(NSArray<YuFullScreenTranslateLine *> *)lines
                                                    splitMode:(BOOL)splitMode;
- (void)yu_fullscreentranslate_show;
- (void)yu_fullscreentranslate_showFloatingResult;
- (void)yu_fullscreentranslate_dismiss;
@end
