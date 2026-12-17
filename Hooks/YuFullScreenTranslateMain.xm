#import "YuFullScreenTranslateConfig.h"

%ctor {
    @autoreleasepool {
        [YuFullScreenTranslateConfig yu_fullscreentranslate_shared];
    }
}
