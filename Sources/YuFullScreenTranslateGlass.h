#pragma once

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Main-thread, noninteractive background for a horizontal capsule. Size it to
/// the bar's bounds; place buttons and labels above it, not inside it.
/// The immutable freeze is shared, not copied. It must match the window's
/// centered aspect-fill backdrop. Reuse for layout changes; release the view
/// when dismissing that freeze and create a new one for a different image.
@interface YuFullScreenTranslateGlass : UIView
- (instancetype)initWithImage:(UIImage *)image;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithFrame:(CGRect)frame NS_UNAVAILABLE;
- (nullable instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;
@end

NS_ASSUME_NONNULL_END
