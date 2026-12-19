#import "YuFullScreenTranslateContent.h"
#import <math.h>

static BOOL yu_fullscreentranslate_validContentRect(CGRect rect) {
    return !CGRectIsNull(rect) && !CGRectIsInfinite(rect) &&
        isfinite(rect.origin.x) && isfinite(rect.origin.y) &&
        isfinite(rect.size.width) && isfinite(rect.size.height) &&
        rect.size.width > 0 && rect.size.height > 0;
}

CGRect yu_fullscreentranslate_normalizedStatusBarRegion(
    CGRect statusFrame, CGRect screenBounds, BOOL hidden) {
    if (hidden || !yu_fullscreentranslate_validContentRect(screenBounds) ||
        !yu_fullscreentranslate_validContentRect(statusFrame)) return CGRectNull;
    CGRect clipped = CGRectIntersection(statusFrame, screenBounds);
    if (!yu_fullscreentranslate_validContentRect(clipped)) return CGRectNull;
    // Trust only a plausible, full-width top status strip. Never guess a fixed
    // percentage of the screen: that can remove navigation titles/fullscreen text.
    CGFloat width = CGRectGetWidth(screenBounds), height = CGRectGetHeight(screenBounds);
    if (CGRectGetMinY(clipped) - CGRectGetMinY(screenBounds) > 2.0 ||
        CGRectGetWidth(clipped) < width * 0.8 ||
        CGRectGetHeight(clipped) > MIN(width, height) * 0.20) return CGRectNull;
    return CGRectMake((CGRectGetMinX(clipped) - CGRectGetMinX(screenBounds)) / width,
                      (CGRectGetMinY(clipped) - CGRectGetMinY(screenBounds)) / height,
                      CGRectGetWidth(clipped) / width, CGRectGetHeight(clipped) / height);
}

BOOL yu_fullscreentranslate_shouldSkipOCRText(
    NSString *text, CGRect visionBox, CGRect statusRegion) {
    // Unicode letters includes Chinese/Japanese/Korean, not just Latin A-Z.
    // Keep mixed text ("Chapter 2", "iOS 16.1"); ignore numbers/symbols only.
    if (![text isKindOfClass:NSString.class] ||
        [text rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound) return YES;
    if (!yu_fullscreentranslate_validContentRect(statusRegion) ||
        !yu_fullscreentranslate_validContentRect(visionBox)) return NO;
    CGRect topLeft = CGRectMake(visionBox.origin.x, 1.0 - CGRectGetMaxY(visionBox),
                               visionBox.size.width, visionBox.size.height);
    CGRect overlap = CGRectIntersection(topLeft, statusRegion);
    if (!yu_fullscreentranslate_validContentRect(overlap)) return NO;
    CGFloat fraction = (overlap.size.width * overlap.size.height) /
        (topLeft.size.width * topLeft.size.height);
    return fraction >= 0.6 && CGRectContainsPoint(statusRegion,
        CGPointMake(CGRectGetMidX(topLeft), CGRectGetMidY(topLeft)));
}

static NSString *yu_fullscreentranslate_contentComparisonKey(NSString *text) {
    if (![text isKindOfClass:NSString.class]) return @"";
    NSArray<NSString *> *parts = [[text precomposedStringWithCanonicalMapping]
        componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableArray<NSString *> *nonempty = [NSMutableArray array];
    for (NSString *part in parts) if (part.length) [nonempty addObject:part];
    // Keep case, punctuation and word boundaries meaningful.
    return [nonempty componentsJoinedByString:@" "];
}

BOOL yu_fullscreentranslate_shouldOverlayText(
    NSString *source, NSString *translation, BOOL available) {
    if (!available) return NO;
    NSString *src = yu_fullscreentranslate_contentComparisonKey(source);
    NSString *dst = yu_fullscreentranslate_contentComparisonKey(translation);
    return src.length > 0 && dst.length > 0 && ![src isEqualToString:dst];
}
