#pragma once
#import <UIKit/UIKit.h>

// Only instantiated in SpringBoard for a user-requested operation.
@interface YuFullScreenTranslateScreenGuard : NSObject
- (instancetype)initWithInterruption:(dispatch_block_t)interruption;
- (BOOL)yu_fullscreentranslate_canPresent;
@end
