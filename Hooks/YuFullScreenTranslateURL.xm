#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <string.h>
#import "YuFullScreenTranslateService.h"

static void (*yu_fullscreentranslate_originalSBOpenVoid)(id, SEL, NSURL *);
static BOOL (*yu_fullscreentranslate_originalSBOpenBool)(id, SEL, NSURL *);

static BOOL yu_fullscreentranslate_isTranslateURL(NSURL *url) {
    return [url.scheme.lowercaseString isEqualToString:@"yufullscreentranslate"] &&
        [url.host.lowercaseString isEqualToString:@"translate"];
}

static BOOL yu_fullscreentranslate_showResultAsFloating(NSURL *url) {
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name.lowercaseString isEqualToString:@"mode"] &&
            [item.value.lowercaseString isEqualToString:@"full"]) {
            return NO;
        }
    }
    return YES;
}

static void yu_fullscreentranslate_sbOpenVoid(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        [[YuFullScreenTranslateService yu_fullscreentranslate_shared]
            yu_fullscreentranslate_handleTriggerWithFloatingResult:yu_fullscreentranslate_showResultAsFloating(url)];
        return;
    }
    yu_fullscreentranslate_originalSBOpenVoid(self, selector, url);
}

static BOOL yu_fullscreentranslate_sbOpenBool(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        [[YuFullScreenTranslateService yu_fullscreentranslate_shared]
            yu_fullscreentranslate_handleTriggerWithFloatingResult:yu_fullscreentranslate_showResultAsFloating(url)];
        return YES;
    }
    return yu_fullscreentranslate_originalSBOpenBool(self, selector, url);
}

static const char *yu_fullscreentranslate_skipTypeQualifiers(const char *type) {
    while (*type && strchr("rnNoORV", *type)) ++type;
    return type;
}

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        Class springBoard = NSClassFromString(@"SpringBoard");
        SEL selector = NSSelectorFromString(@"applicationOpenURL:");
        Method method = springBoard ? class_getInstanceMethod(springBoard, selector) : NULL;
        if (!method || method_getNumberOfArguments(method) != 3) return;
        char types[32] = {0};
        method_getReturnType(method, types, sizeof(types));
        const char *result = yu_fullscreentranslate_skipTypeQualifiers(types);
        char argument[32] = {0};
        method_getArgumentType(method, 2, argument, sizeof(argument));
        if (yu_fullscreentranslate_skipTypeQualifiers(argument)[0] != '@') return;
        if (*result == 'v') {
            MSHookMessageEx(springBoard, selector, (IMP)yu_fullscreentranslate_sbOpenVoid,
                (IMP *)&yu_fullscreentranslate_originalSBOpenVoid);
        } else if (*result == 'B' || *result == 'c') {
            MSHookMessageEx(springBoard, selector, (IMP)yu_fullscreentranslate_sbOpenBool,
                (IMP *)&yu_fullscreentranslate_originalSBOpenBool);
        }
    }
}
