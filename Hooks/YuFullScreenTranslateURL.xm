#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <string.h>
#import <stdlib.h>
#import <notify.h>
#import <mach-o/dyld.h>
#import "YuFullScreenTranslateService.h"

static void (*yu_fullscreentranslate_originalSBOpenVoid)(id, SEL, NSURL *);
static BOOL (*yu_fullscreentranslate_originalSBOpenBool)(id, SEL, NSURL *);
static void (*yu_fullscreentranslate_originalSBOpenPublicVoid)(id, SEL, NSURL *, BOOL);
static BOOL (*yu_fullscreentranslate_originalSBOpenPublicBool)(id, SEL, NSURL *, BOOL);
static void (*yu_fullscreentranslate_originalUIApplicationCommandVoid)(id, SEL, NSURL *);
static BOOL (*yu_fullscreentranslate_originalUIApplicationCommandBool)(id, SEL, NSURL *);
static BOOL (*yu_fullscreentranslate_originalUICanOpen)(id, SEL, NSURL *);
static BOOL (*yu_fullscreentranslate_originalUIOpen)(id, SEL, NSURL *);
static void (*yu_fullscreentranslate_originalUIAsync)(id, SEL, NSURL *, NSDictionary *, void (^)(BOOL));
static BOOL (*yu_fullscreentranslate_originalLSOpen)(id, SEL, NSURL *, NSDictionary *, NSError **);
static BOOL (*yu_fullscreentranslate_originalLSOptions)(id, SEL, NSURL *, NSDictionary *);
static void (*yu_fullscreentranslate_originalLSAsync)(id, SEL, NSURL *, id, void (^)(NSDictionary *, NSError *));
static BOOL (*yu_fullscreentranslate_originalSensitive)(id, SEL, NSURL *, NSDictionary *);
static BOOL (*yu_fullscreentranslate_originalSensitiveError)(id, SEL, NSURL *, NSDictionary *, NSError **);

static BOOL yu_fullscreentranslate_isSpringBoard(void) {
    return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
}

static BOOL yu_fullscreentranslate_isTranslateURL(NSURL *url) {
    return [url.scheme.lowercaseString isEqualToString:@"yufullscreentranslate"] &&
        [url.host.lowercaseString isEqualToString:@"translate"];
}

static BOOL yu_fullscreentranslate_showResultAsFloating(NSURL *url) {
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name.lowercaseString isEqualToString:@"mode"] &&
            [item.value.lowercaseString isEqualToString:@"float"]) {
            return YES;
        }
    }
    // Full in-place translated screen is the normal, direct result.
    return NO;
}

static BOOL yu_fullscreentranslate_sendToSpringBoard(NSURL *url) {
    NSString *name = yu_fullscreentranslate_showResultAsFloating(url)
        ? @"com.yu.fullscreentranslate.url.float"
        : @"com.yu.fullscreentranslate.url.full";
    return notify_post(name.UTF8String) == NOTIFY_STATUS_OK;
}

static BOOL yu_fullscreentranslate_consumeURL(NSURL *url) {
    if (!yu_fullscreentranslate_isTranslateURL(url)) return NO;
    if (yu_fullscreentranslate_isSpringBoard()) {
        [[YuFullScreenTranslateService yu_fullscreentranslate_shared]
            yu_fullscreentranslate_handleTriggerWithFloatingResult:yu_fullscreentranslate_showResultAsFloating(url)];
        return YES;
    }
    return yu_fullscreentranslate_sendToSpringBoard(url);
}

static void yu_fullscreentranslate_sbOpenVoid(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_consumeURL(url)) return;
    if (yu_fullscreentranslate_originalSBOpenVoid) {
        yu_fullscreentranslate_originalSBOpenVoid(self, selector, url);
    }
}

static BOOL yu_fullscreentranslate_sbOpenBool(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalSBOpenBool
        ? yu_fullscreentranslate_originalSBOpenBool(self, selector, url) : NO;
}

static void yu_fullscreentranslate_sbOpenPublicVoid(id self, SEL selector, NSURL *url, BOOL publicOnly) {
    if (yu_fullscreentranslate_consumeURL(url)) return;
    if (yu_fullscreentranslate_originalSBOpenPublicVoid) {
        yu_fullscreentranslate_originalSBOpenPublicVoid(self, selector, url, publicOnly);
    }
}

static BOOL yu_fullscreentranslate_sbOpenPublicBool(id self, SEL selector, NSURL *url, BOOL publicOnly) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalSBOpenPublicBool
        ? yu_fullscreentranslate_originalSBOpenPublicBool(self, selector, url, publicOnly) : NO;
}

static const char *yu_fullscreentranslate_skipQualifiers(const char *type) {
    if (!type) return "";
    while (*type && strchr("rnNoORV", *type)) ++type;
    return type;
}

static BOOL yu_fullscreentranslate_isObjectType(const char *type) {
    const char *value = yu_fullscreentranslate_skipQualifiers(type);
    if (value[0] != '@') return NO;
    if (value[1] == '\0') return YES;
    if (value[1] != '"') return NO;
    size_t length = strlen(value);
    return length >= 4 && value[length - 1] == '"';
}

static BOOL yu_fullscreentranslate_isBoolType(const char *type) {
    const char *value = yu_fullscreentranslate_skipQualifiers(type);
    return (value[0] == 'B' || value[0] == 'c') && value[1] == '\0';
}

static void yu_fullscreentranslate_installSBPublicURLHook(Class springBoard) {
    if (!springBoard) return;
    SEL selector = NSSelectorFromString(@"applicationOpenURL:publicURLsOnly:");
    Method method = class_getInstanceMethod(springBoard, selector);
    if (!method || method_getNumberOfArguments(method) != 4) return;

    char *result = method_copyReturnType(method);
    char *selfArgument = method_copyArgumentType(method, 0);
    char *selectorArgument = method_copyArgumentType(method, 1);
    char *urlArgument = method_copyArgumentType(method, 2);
    char *boolArgument = method_copyArgumentType(method, 3);
    const char *selectorType = yu_fullscreentranslate_skipQualifiers(selectorArgument);
    BOOL valid = yu_fullscreentranslate_isObjectType(selfArgument) &&
        selectorType[0] == ':' && selectorType[1] == '\0' &&
        yu_fullscreentranslate_isObjectType(urlArgument) &&
        yu_fullscreentranslate_isBoolType(boolArgument);
    const char *returnType = yu_fullscreentranslate_skipQualifiers(result);

    if (valid && returnType[0] == 'v' && returnType[1] == '\0') {
        if (!yu_fullscreentranslate_originalSBOpenPublicVoid) {
            MSHookMessageEx(springBoard, selector, (IMP)yu_fullscreentranslate_sbOpenPublicVoid,
                (IMP *)&yu_fullscreentranslate_originalSBOpenPublicVoid);
        }
    } else if (valid && yu_fullscreentranslate_isBoolType(result) && returnType[1] == '\0') {
        if (!yu_fullscreentranslate_originalSBOpenPublicBool) {
            MSHookMessageEx(springBoard, selector, (IMP)yu_fullscreentranslate_sbOpenPublicBool,
                (IMP *)&yu_fullscreentranslate_originalSBOpenPublicBool);
        }
    }

    free(result);
    free(selfArgument);
    free(selectorArgument);
    free(urlArgument);
    free(boolArgument);
}

static void yu_fullscreentranslate_uiApplicationCommandVoid(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_consumeURL(url)) return;
    if (yu_fullscreentranslate_originalUIApplicationCommandVoid) {
        yu_fullscreentranslate_originalUIApplicationCommandVoid(self, selector, url);
    }
}

static BOOL yu_fullscreentranslate_uiApplicationCommandBool(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalUIApplicationCommandBool
        ? yu_fullscreentranslate_originalUIApplicationCommandBool(self, selector, url) : NO;
}

static BOOL yu_fullscreentranslate_uiCanOpen(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_isTranslateURL(url)) return YES;
    return yu_fullscreentranslate_originalUICanOpen
        ? yu_fullscreentranslate_originalUICanOpen(self, selector, url) : NO;
}

static BOOL yu_fullscreentranslate_uiOpen(id self, SEL selector, NSURL *url) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalUIOpen
        ? yu_fullscreentranslate_originalUIOpen(self, selector, url) : NO;
}

static void yu_fullscreentranslate_uiAsync(id self, SEL selector, NSURL *url,
                                            NSDictionary *options, void (^completion)(BOOL)) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        BOOL accepted = yu_fullscreentranslate_consumeURL(url);
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{ completion(accepted); });
        return;
    }
    if (yu_fullscreentranslate_originalUIAsync) {
        yu_fullscreentranslate_originalUIAsync(self, selector, url, options, completion);
    }
}

static BOOL yu_fullscreentranslate_lsOpen(id self, SEL selector, NSURL *url,
                                           NSDictionary *options, NSError **error) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        BOOL accepted = yu_fullscreentranslate_consumeURL(url);
        if (error) *error = accepted ? nil : [NSError errorWithDomain:@"com.yu.fullscreentranslate.url"
            code:1 userInfo:@{NSLocalizedDescriptionKey: @"全屏翻译 URL 未送达 SpringBoard"}];
        return accepted;
    }
    return yu_fullscreentranslate_originalLSOpen
        ? yu_fullscreentranslate_originalLSOpen(self, selector, url, options, error) : NO;
}

static BOOL yu_fullscreentranslate_lsOptions(id self, SEL selector, NSURL *url,
                                              NSDictionary *options) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalLSOptions
        ? yu_fullscreentranslate_originalLSOptions(self, selector, url, options) : NO;
}

static void yu_fullscreentranslate_lsAsync(id self, SEL selector, NSURL *url, id configuration,
                                            void (^completion)(NSDictionary *, NSError *)) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        BOOL accepted = yu_fullscreentranslate_consumeURL(url);
        if (completion) dispatch_async(dispatch_get_main_queue(), ^{
            NSError *error = accepted ? nil : [NSError errorWithDomain:@"com.yu.fullscreentranslate.url"
                code:1 userInfo:@{NSLocalizedDescriptionKey: @"全屏翻译 URL 未送达 SpringBoard"}];
            completion(accepted ? @{} : nil, error);
        });
        return;
    }
    if (yu_fullscreentranslate_originalLSAsync) {
        yu_fullscreentranslate_originalLSAsync(self, selector, url, configuration, completion);
    }
}

static BOOL yu_fullscreentranslate_sensitive(id self, SEL selector, NSURL *url,
                                              NSDictionary *options) {
    if (yu_fullscreentranslate_consumeURL(url)) return YES;
    return yu_fullscreentranslate_originalSensitive
        ? yu_fullscreentranslate_originalSensitive(self, selector, url, options) : NO;
}

static BOOL yu_fullscreentranslate_sensitiveError(id self, SEL selector, NSURL *url,
                                                   NSDictionary *options, NSError **error) {
    if (yu_fullscreentranslate_isTranslateURL(url)) {
        BOOL accepted = yu_fullscreentranslate_consumeURL(url);
        if (error) *error = accepted ? nil : [NSError errorWithDomain:@"com.yu.fullscreentranslate.url"
            code:1 userInfo:@{NSLocalizedDescriptionKey: @"全屏翻译 URL 未送达 SpringBoard"}];
        return accepted;
    }
    return yu_fullscreentranslate_originalSensitiveError
        ? yu_fullscreentranslate_originalSensitiveError(self, selector, url, options, error) : NO;
}

static void yu_fullscreentranslate_install(Class klass, NSString *name, const char *returns,
                                             NSUInteger argumentCount, IMP replacement, IMP *original) {
    if (!klass || !original || *original) return;
    SEL selector = NSSelectorFromString(name);
    Method method = class_getInstanceMethod(klass, selector);
    if (!method || method_getNumberOfArguments(method) != argumentCount) return;

    char type[64] = {0};
    method_getReturnType(method, type, sizeof(type));
    if (!strchr(returns, yu_fullscreentranslate_skipQualifiers(type)[0])) return;
    for (NSUInteger index = 2; index < argumentCount; index++) {
        memset(type, 0, sizeof(type));
        method_getArgumentType(method, (unsigned int)index, type, sizeof(type));
        const char *argument = yu_fullscreentranslate_skipQualifiers(type);
        BOOL errorArgument = index == argumentCount - 1 && [name hasSuffix:@"error:"];
        if (errorArgument) {
            if (argument[0] != '^' || argument[1] != '@') return;
        } else if (argument[0] != '@') {
            return;
        }
    }
    MSHookMessageEx(klass, selector, replacement, original);
}

static void yu_fullscreentranslate_installProductionHooks(void) {
    @autoreleasepool {
        Class springBoard = NSClassFromString(@"SpringBoard");
        yu_fullscreentranslate_installSBPublicURLHook(springBoard);
        yu_fullscreentranslate_install(springBoard, @"applicationOpenURL:", "v", 3,
            (IMP)yu_fullscreentranslate_sbOpenVoid, (IMP *)&yu_fullscreentranslate_originalSBOpenVoid);
        yu_fullscreentranslate_install(springBoard, @"applicationOpenURL:", "Bc", 3,
            (IMP)yu_fullscreentranslate_sbOpenBool, (IMP *)&yu_fullscreentranslate_originalSBOpenBool);

        Class application = NSClassFromString(@"UIApplication");
        yu_fullscreentranslate_install(application, @"applicationOpenURL:", "v", 3,
            (IMP)yu_fullscreentranslate_uiApplicationCommandVoid,
            (IMP *)&yu_fullscreentranslate_originalUIApplicationCommandVoid);
        yu_fullscreentranslate_install(application, @"applicationOpenURL:", "Bc", 3,
            (IMP)yu_fullscreentranslate_uiApplicationCommandBool,
            (IMP *)&yu_fullscreentranslate_originalUIApplicationCommandBool);
        yu_fullscreentranslate_install(application, @"canOpenURL:", "Bc", 3,
            (IMP)yu_fullscreentranslate_uiCanOpen, (IMP *)&yu_fullscreentranslate_originalUICanOpen);
        yu_fullscreentranslate_install(application, @"openURL:", "Bc", 3,
            (IMP)yu_fullscreentranslate_uiOpen, (IMP *)&yu_fullscreentranslate_originalUIOpen);
        yu_fullscreentranslate_install(application, @"openURL:options:completionHandler:", "v", 5,
            (IMP)yu_fullscreentranslate_uiAsync, (IMP *)&yu_fullscreentranslate_originalUIAsync);

        Class workspace = NSClassFromString(@"LSApplicationWorkspace");
        yu_fullscreentranslate_install(workspace, @"openURL:withOptions:error:", "Bc", 5,
            (IMP)yu_fullscreentranslate_lsOpen, (IMP *)&yu_fullscreentranslate_originalLSOpen);
        yu_fullscreentranslate_install(workspace, @"openURL:withOptions:", "Bc", 4,
            (IMP)yu_fullscreentranslate_lsOptions, (IMP *)&yu_fullscreentranslate_originalLSOptions);
        yu_fullscreentranslate_install(workspace, @"openURL:configuration:completionHandler:", "v", 5,
            (IMP)yu_fullscreentranslate_lsAsync, (IMP *)&yu_fullscreentranslate_originalLSAsync);
        yu_fullscreentranslate_install(workspace, @"openSensitiveURL:withOptions:", "Bc", 4,
            (IMP)yu_fullscreentranslate_sensitive, (IMP *)&yu_fullscreentranslate_originalSensitive);
        yu_fullscreentranslate_install(workspace, @"openSensitiveURL:withOptions:error:", "Bc", 5,
            (IMP)yu_fullscreentranslate_sensitiveError, (IMP *)&yu_fullscreentranslate_originalSensitiveError);
    }
}

static BOOL yu_fullscreentranslate_scanPending;
static void yu_fullscreentranslate_scheduleHookScan(void) {
    if (__atomic_exchange_n(&yu_fullscreentranslate_scanPending, YES, __ATOMIC_RELAXED)) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        __atomic_store_n(&yu_fullscreentranslate_scanPending, NO, __ATOMIC_RELAXED);
        yu_fullscreentranslate_installProductionHooks();
    });
}

static void yu_fullscreentranslate_imageAdded(__unused const struct mach_header *header,
                                               __unused intptr_t slide) {
    yu_fullscreentranslate_scheduleHookScan();
}

static void yu_fullscreentranslate_installNotificationObservers(void) {
    if (!yu_fullscreentranslate_isSpringBoard()) return;
    static int floatingToken = -1;
    static int fullToken = -1;
    notify_register_dispatch("com.yu.fullscreentranslate.url.float", &floatingToken,
        dispatch_get_main_queue(), ^(__unused int token) {
            [[YuFullScreenTranslateService yu_fullscreentranslate_shared]
                yu_fullscreentranslate_handleTriggerWithFloatingResult:YES];
        });
    notify_register_dispatch("com.yu.fullscreentranslate.url.full", &fullToken,
        dispatch_get_main_queue(), ^(__unused int token) {
            [[YuFullScreenTranslateService yu_fullscreentranslate_shared]
                yu_fullscreentranslate_handleTriggerWithFloatingResult:NO];
        });
}

%ctor {
    @autoreleasepool {
        yu_fullscreentranslate_installNotificationObservers();
        yu_fullscreentranslate_installProductionHooks();
        _dyld_register_func_for_add_image(yu_fullscreentranslate_imageAdded);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *notification) {
                yu_fullscreentranslate_scheduleHookScan();
            }];
    }
}
