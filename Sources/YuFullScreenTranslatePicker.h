#pragma once
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, YuFullScreenTranslateChoice) {
    YuFullScreenTranslateChoiceCancel,
    YuFullScreenTranslateChoiceLens,
    YuFullScreenTranslateChoiceTranslate,
};
typedef void (^YuFullScreenTranslateSelection)(YuFullScreenTranslateChoice choice);

@interface YuFullScreenTranslatePicker : UIViewController
- (instancetype)initWithImage:(UIImage *)image selection:(YuFullScreenTranslateSelection)selection;
@end
