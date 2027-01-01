#pragma once

#import <UIKit/UIKit.h>

@interface YuFullScreenTranslateService : NSObject
+ (instancetype)yu_fullscreentranslate_shared;
- (void)yu_fullscreentranslate_handleTrigger;
- (void)yu_fullscreentranslate_handlePicker;
@end
