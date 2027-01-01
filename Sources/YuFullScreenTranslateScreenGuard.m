#import "YuFullScreenTranslateScreenGuard.h"
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>

// Refuse capture when the lock query is not available or its ABI is different.
static BOOL yu_fullscreentranslate_unlocked(void) {
    Class k = NSClassFromString(@"SBLockScreenManager");
    SEL shared = NSSelectorFromString(@"sharedInstance"), locked = NSSelectorFromString(@"isUILocked");
    Method create = k ? class_getClassMethod(k,shared) : NULL;
    Method query = k ? class_getInstanceMethod(k,locked) : NULL;
    if (!create || !query || method_getNumberOfArguments(create)!=2 || method_getNumberOfArguments(query)!=2) return NO;
    char a[16]={0}, b[16]={0};
    method_getReturnType(create,a,sizeof(a));
    method_getReturnType(query,b,sizeof(b));
    if (*a!='@' || (*b!='B' && *b!='c')) return NO;
    @try {
        id instance = ((id(*)(id, SEL))objc_msgSend)((id)k,shared);
        return [instance isKindOfClass:k] && !((BOOL(*)(id, SEL))objc_msgSend)(instance,locked);
    } @catch (__unused NSException *error) { return NO; }
}

@implementation YuFullScreenTranslateScreenGuard {
    int _lockToken, _displayToken;
    dispatch_block_t _interrupt;
    CGSize _size;
    UIDeviceOrientation _orientation;
    BOOL _observing;
}

- (instancetype)initWithInterruption:(dispatch_block_t)interruption {
    if (!(self = [super init])) return nil;
    _lockToken = _displayToken = -1;
    _interrupt = [interruption copy];
    _size = UIScreen.mainScreen.bounds.size;
    __weak typeof(self) weakSelf = self;
    int token = -1;
    if (notify_register_dispatch("com.apple.springboard.lockstate",&token,dispatch_get_main_queue(),^(__unused int t){
        [weakSelf yu_fullscreentranslate_interrupt:nil];
    }) != NOTIFY_STATUS_OK) return nil;
    _lockToken = token;
    if (notify_register_dispatch("com.apple.iokit.hid.displayStatus",&token,dispatch_get_main_queue(),^(int t){
        uint64_t state = 0;
        if (notify_get_state(t,&state)!=NOTIFY_STATUS_OK || !state) [weakSelf yu_fullscreentranslate_interrupt:nil];
    }) == NOTIFY_STATUS_OK) _displayToken = token;
    if (![self yu_fullscreentranslate_canPresent]) return nil;
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    for (NSString *name in @[UIApplicationDidReceiveMemoryWarningNotification,UIApplicationDidEnterBackgroundNotification,
                             UIApplicationProtectedDataWillBecomeUnavailable,UIScreenModeDidChangeNotification])
        [nc addObserver:self selector:@selector(yu_fullscreentranslate_interrupt:) name:name object:nil];
    [UIDevice.currentDevice beginGeneratingDeviceOrientationNotifications];
    _observing = YES;
    _orientation = UIDevice.currentDevice.orientation;
    [nc addObserver:self selector:@selector(yu_fullscreentranslate_rotated:) name:UIDeviceOrientationDidChangeNotification object:nil];
    return self;
}
- (BOOL)yu_fullscreentranslate_canPresent {
    uint64_t power = 1;
    if (_displayToken>=0 && notify_get_state(_displayToken,&power)==NOTIFY_STATUS_OK && power==0) return NO;
    return _interrupt && _lockToken>=0 && CGSizeEqualToSize(_size,UIScreen.mainScreen.bounds.size) && yu_fullscreentranslate_unlocked();
}
- (void)yu_fullscreentranslate_rotated:(NSNotification *)note {
    UIDeviceOrientation now = UIDevice.currentDevice.orientation;
    if (UIDeviceOrientationIsValidInterfaceOrientation(now)) {
        BOOL changed = UIDeviceOrientationIsValidInterfaceOrientation(_orientation) && _orientation!=now;
        _orientation = now;
        if (changed || !CGSizeEqualToSize(_size,UIScreen.mainScreen.bounds.size)) [self yu_fullscreentranslate_interrupt:note];
    }
}
- (void)yu_fullscreentranslate_interrupt:(__unused NSNotification *)note {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(),^{ [weakSelf yu_fullscreentranslate_interrupt:nil]; });
        return;
    }
    dispatch_block_t action = _interrupt;
    _interrupt = nil;
    if (action) action();
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (_lockToken>=0) notify_cancel(_lockToken);
    if (_displayToken>=0) notify_cancel(_displayToken);
    if (_observing) [UIDevice.currentDevice endGeneratingDeviceOrientationNotifications];
}
@end
