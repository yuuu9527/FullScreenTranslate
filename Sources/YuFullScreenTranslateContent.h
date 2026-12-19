#pragma once

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

// All rectangles below are normalized, top-left-origin screenshot coordinates,
// except the Vision observation passed to shouldSkipOCRText (bottom-left origin).
FOUNDATION_EXPORT CGRect yu_fullscreentranslate_normalizedStatusBarRegion(
    CGRect statusFrame, CGRect screenBounds, BOOL hidden);
FOUNDATION_EXPORT BOOL yu_fullscreentranslate_shouldSkipOCRText(
    NSString *text, CGRect visionBox, CGRect statusRegion);
FOUNDATION_EXPORT BOOL yu_fullscreentranslate_shouldOverlayText(
    NSString *source, NSString *translation, BOOL available);
