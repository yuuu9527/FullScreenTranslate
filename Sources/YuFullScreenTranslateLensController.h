#pragma once
#import <UIKit/UIKit.h>

@interface YuFullScreenTranslateLensController : UIViewController
- (instancetype)initWithImage:(UIImage *)image onClose:(dispatch_block_t)onClose;
- (void)yu_fullscreentranslate_invalidate;
@end
