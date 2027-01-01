/* Native fixture scaffold. ci/test-url-hooks.py inserts the production hook body at the marker. */
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NOTIFY_STATUS_OK 0
static unsigned checks;
#define CHECK(condition) do { checks++; if (!(condition)) { \
    fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); abort(); \
} } while (0)

static BOOL fixtureSpringBoardContext = YES;
static BOOL fixtureHostsAvailable = YES;
static unsigned hookInstallCount;
static unsigned notifyCount;
static int notifyStatus;
static NSMutableArray<NSString *> *notifyNames;
static unsigned serviceTriggerCount, servicePickerCount;
static unsigned originalSpringBoardCalls;
static unsigned originalPublicVoidCalls;
static unsigned originalPublicBoolCalls;
static unsigned originalApplicationCommandCalls;
static unsigned originalCanOpenCalls;
static unsigned originalOpenCalls;
static unsigned originalUIAsyncCalls;
static unsigned originalWorkspaceErrorCalls;
static unsigned originalWorkspaceOptionsCalls;
static unsigned originalWorkspaceAsyncCalls;
static unsigned originalSensitiveCalls;
static unsigned originalSensitiveErrorCalls;
static NSURL *forwardedURL;
static NSDictionary *forwardedOptions;
static id forwardedConfiguration;
static void *forwardedErrorSlot;
static BOOL originalBoolResult;
static NSError *sentinelError;
static NSDictionary *sentinelDictionary;
static void (^expectedUICompletion)(BOOL);
static BOOL uiCompletionIdentity;
static void (^expectedWorkspaceCompletion)(NSDictionary *, NSError *);
static BOOL workspaceCompletionIdentity;

static BOOL fixtureIsSpringBoard(void) { return fixtureSpringBoardContext; }

static int notify_post(const char *name) {
    notifyCount++;
    if (name) [notifyNames addObject:[NSString stringWithUTF8String:name]];
    return notifyStatus;
}

static NSString *lastNotifyName(void) { return notifyNames.lastObject; }

@interface YuFullScreenTranslateService : NSObject
+ (instancetype)yu_fullscreentranslate_shared;
- (void)yu_fullscreentranslate_handleTrigger;
- (void)yu_fullscreentranslate_handlePicker;
@end

@implementation YuFullScreenTranslateService
+ (instancetype)yu_fullscreentranslate_shared {
    static YuFullScreenTranslateService *service;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ service = [YuFullScreenTranslateService new]; });
    return service;
}
- (void)yu_fullscreentranslate_handlePicker { servicePickerCount++; }
- (void)yu_fullscreentranslate_handleTrigger {
    serviceTriggerCount++;
}
@end

@interface YuFullScreenTranslateFixtureSpringBoard : NSObject
- (void)applicationOpenURL:(NSURL *)url;
@end
@implementation YuFullScreenTranslateFixtureSpringBoard
- (void)applicationOpenURL:(NSURL *)url {
    originalSpringBoardCalls++;
    forwardedURL = url;
}
@end

@interface YuFullScreenTranslateFixtureApplication : NSObject
- (void)applicationOpenURL:(NSURL *)url;
- (BOOL)canOpenURL:(NSURL *)url;
- (BOOL)openURL:(NSURL *)url;
- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL))completion;
@end
@implementation YuFullScreenTranslateFixtureApplication
- (void)applicationOpenURL:(NSURL *)url {
    originalApplicationCommandCalls++;
    forwardedURL = url;
}
- (BOOL)canOpenURL:(NSURL *)url {
    originalCanOpenCalls++;
    forwardedURL = url;
    return originalBoolResult;
}
- (BOOL)openURL:(NSURL *)url {
    originalOpenCalls++;
    forwardedURL = url;
    return originalBoolResult;
}
- (void)openURL:(NSURL *)url options:(NSDictionary *)options completionHandler:(void (^)(BOOL))completion {
    originalUIAsyncCalls++;
    forwardedURL = url;
    forwardedOptions = options;
    uiCompletionIdentity = completion == expectedUICompletion;
    if (completion) completion(NO);
}
@end

@interface YuFullScreenTranslateFixtureWorkspace : NSObject
- (BOOL)openURL:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error;
- (BOOL)openURL:(NSURL *)url withOptions:(NSDictionary *)options;
- (void)openURL:(NSURL *)url configuration:(id)configuration completionHandler:(void (^)(NSDictionary *, NSError *))completion;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error;
@end
@implementation YuFullScreenTranslateFixtureWorkspace
- (BOOL)openURL:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error {
    originalWorkspaceErrorCalls++;
    forwardedURL = url;
    forwardedOptions = options;
    forwardedErrorSlot = (void *)error;
    if (error) *error = sentinelError;
    return originalBoolResult;
}
- (BOOL)openURL:(NSURL *)url withOptions:(NSDictionary *)options {
    originalWorkspaceOptionsCalls++;
    forwardedURL = url;
    forwardedOptions = options;
    return originalBoolResult;
}
- (void)openURL:(NSURL *)url configuration:(id)configuration completionHandler:(void (^)(NSDictionary *, NSError *))completion {
    originalWorkspaceAsyncCalls++;
    forwardedURL = url;
    forwardedConfiguration = configuration;
    workspaceCompletionIdentity = completion == expectedWorkspaceCompletion;
    if (completion) completion(sentinelDictionary, sentinelError);
}
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options {
    originalSensitiveCalls++;
    forwardedURL = url;
    forwardedOptions = options;
    return originalBoolResult;
}
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options error:(NSError **)error {
    originalSensitiveErrorCalls++;
    forwardedURL = url;
    forwardedOptions = options;
    forwardedErrorSlot = (void *)error;
    if (error) *error = sentinelError;
    return originalBoolResult;
}
@end

static Class yu_fullscreentranslate_fixtureClass(NSString *name) {
    if (!fixtureHostsAvailable) return Nil;
    if ([name isEqualToString:@"SpringBoard"]) return YuFullScreenTranslateFixtureSpringBoard.class;
    if ([name isEqualToString:@"UIApplication"]) return YuFullScreenTranslateFixtureApplication.class;
    if ([name isEqualToString:@"LSApplicationWorkspace"]) return YuFullScreenTranslateFixtureWorkspace.class;
    return Nil; // Never fall through to host macOS private/system classes.
}

static void MSHookMessageEx(Class klass, SEL selector, IMP replacement, IMP *original) {
    Method method = klass ? class_getInstanceMethod(klass, selector) : NULL;
    CHECK(method != NULL);
    CHECK(replacement != NULL && original != NULL);
    *original = method_getImplementation(method);
    CHECK(*original != NULL);
    method_setImplementation(method, replacement);
    hookInstallCount++;
}

/* PRODUCTION_URL_HOOKS_INSERTED_HERE */

static BOOL publicBoolOriginalResult;
static NSURL *publicForwardedURL;
static BOOL publicForwardedFlag;
static Class addPublicFixture(NSString *name, const char *types, IMP original) {
    Class klass = objc_allocateClassPair(NSObject.class, name.UTF8String, 0);
    CHECK(klass != Nil);
    SEL selector = NSSelectorFromString(@"applicationOpenURL:publicURLsOnly:");
    CHECK(class_addMethod(klass, selector, original, types));
    objc_registerClassPair(klass);
    return klass;
}
static void publicVoidOriginal(id self, SEL selector, NSURL *url, BOOL flag) {
    (void)self; (void)selector;
    originalPublicVoidCalls++;
    publicForwardedURL = url;
    publicForwardedFlag = flag;
}
static BOOL publicBoolOriginal(id self, SEL selector, NSURL *url, BOOL flag) {
    (void)self; (void)selector;
    originalPublicBoolCalls++;
    publicForwardedURL = url;
    publicForwardedFlag = flag;
    return publicBoolOriginalResult;
}
static void invokePublicVoid(Class klass, id instance, NSURL *url, BOOL flag) {
    SEL selector = NSSelectorFromString(@"applicationOpenURL:publicURLsOnly:");
    void (*implementation)(id, SEL, NSURL *, BOOL) =
        (void (*)(id, SEL, NSURL *, BOOL))class_getMethodImplementation(klass, selector);
    implementation(instance, selector, url, flag);
}
static BOOL invokePublicBool(Class klass, id instance, NSURL *url, BOOL flag) {
    SEL selector = NSSelectorFromString(@"applicationOpenURL:publicURLsOnly:");
    BOOL (*implementation)(id, SEL, NSURL *, BOOL) =
        (BOOL (*)(id, SEL, NSURL *, BOOL))class_getMethodImplementation(klass, selector);
    return implementation(instance, selector, url, flag);
}
static void drainMainQueueUntil(BOOL (^finished)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3.0];
    while (!finished() && deadline.timeIntervalSinceNow > 0) {
        [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                              beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
    CHECK(finished());
}

int main(void) {
    @autoreleasepool {
        notifyNames = [NSMutableArray array];
        sentinelError = [NSError errorWithDomain:@"fixture.original" code:23 userInfo:nil];
        sentinelDictionary = @{ @"fixture": @1 };
        NSURL *translateURL = [NSURL URLWithString:@"yufullscreentranslate://translate"];
        NSURL *defaultURL = [NSURL URLWithString:@"yufullscreentranslate://translate"];
        NSURL *fullURL = [NSURL URLWithString:@"yufullscreentranslate://translate?mode=full"];
        NSURL *diagnoseURL = [NSURL URLWithString:@"yufullscreentranslate://diagnose"];
        NSURL *webURL = [NSURL URLWithString:@"https://example.invalid/path"];
        NSDictionary *options = @{ @"fixture-option": @17 };
        id configuration = @{ @"fixture-configuration": @29 };

        /* Missing host classes are a clean no-op; only fixture-owned classes resolve. */
        fixtureHostsAvailable = NO;
        yu_fullscreentranslate_installProductionHooks();
        CHECK(hookInstallCount == 0);
        fixtureHostsAvailable = YES;

        /* Exercise the full installer against owned runtime classes and typed methods. */
        Class springBoardClass = yu_fullscreentranslate_fixtureClass(@"SpringBoard");
        CHECK(springBoardClass == YuFullScreenTranslateFixtureSpringBoard.class);
        Class productionSpringBoard = YuFullScreenTranslateFixtureSpringBoard.class;
        CHECK(class_addMethod(productionSpringBoard,
            NSSelectorFromString(@"applicationOpenURL:publicURLsOnly:"),
            (IMP)publicVoidOriginal, "v@:r@\"NSURL\"rB"));

        yu_fullscreentranslate_installProductionHooks();
        unsigned firstInstallCount = hookInstallCount;
        printf("URL fixture install count: %u\\n", firstInstallCount);
        CHECK(firstInstallCount > 0);
        yu_fullscreentranslate_installProductionHooks();
        yu_fullscreentranslate_installProductionHooks();
        CHECK(hookInstallCount == firstInstallCount); // repeated scan is idempotent

        /* The one-argument SpringBoard hook consumes translation and preserves others. */
        YuFullScreenTranslateFixtureSpringBoard *springBoard = [YuFullScreenTranslateFixtureSpringBoard new];
        fixtureSpringBoardContext = YES;
        unsigned serviceBefore = serviceTriggerCount;
        NSURL *picker = [NSURL URLWithString:@"yufullscreentranslate://picker"];
        [springBoard applicationOpenURL:picker];
        CHECK(servicePickerCount == 1 && serviceTriggerCount == serviceBefore);
        CHECK(!yu_fullscreentranslate_consumeURL([NSURL URLWithString:@"yufullscreentranslate://picker?mode=full"]));
        CHECK(!yu_fullscreentranslate_consumeURL([NSURL URLWithString:@"other://picker"]));
        [springBoard applicationOpenURL:translateURL];
        CHECK(serviceTriggerCount == serviceBefore + 1);
        [springBoard applicationOpenURL:defaultURL];
        CHECK(serviceTriggerCount == serviceBefore + 2);
        [springBoard applicationOpenURL:fullURL];
        CHECK(serviceTriggerCount == serviceBefore + 3);
        CHECK(originalSpringBoardCalls == 0);
        [springBoard applicationOpenURL:diagnoseURL];
        CHECK(originalSpringBoardCalls == 1 && forwardedURL == diagnoseURL);
        [springBoard applicationOpenURL:webURL];
        CHECK(originalSpringBoardCalls == 2 && forwardedURL == webURL);

        /* The new void selector preserves publicURLsOnly and diagnose forwarding. */
        fixtureSpringBoardContext = NO;
        invokePublicVoid(productionSpringBoard, springBoard, translateURL, YES);
        CHECK(originalPublicVoidCalls == 0);
        CHECK([lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        invokePublicVoid(productionSpringBoard, springBoard, defaultURL, YES);
        CHECK(originalPublicVoidCalls == 0);
        CHECK([lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        invokePublicVoid(productionSpringBoard, springBoard, fullURL, NO);
        CHECK(originalPublicVoidCalls == 0);
        CHECK([lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        invokePublicVoid(productionSpringBoard, springBoard, diagnoseURL, NO);
        CHECK(originalPublicVoidCalls == 1 && publicForwardedURL == diagnoseURL && !publicForwardedFlag);
        invokePublicVoid(productionSpringBoard, springBoard, webURL, YES);
        CHECK(originalPublicVoidCalls == 2 && publicForwardedURL == webURL && publicForwardedFlag);
        notifyStatus = 99; // failed handoff falls through to the untouched original
        invokePublicVoid(productionSpringBoard, springBoard, translateURL, NO);
        CHECK(originalPublicVoidCalls == 3 && publicForwardedURL == translateURL && !publicForwardedFlag);
        notifyStatus = NOTIFY_STATUS_OK;

        /* UIApplication matching, canOpen, ordinary forwarding, and options/completion identity. */
        YuFullScreenTranslateFixtureApplication *application = [YuFullScreenTranslateFixtureApplication new];
        CHECK([application canOpenURL:picker]);
        CHECK([application openURL:picker]);
        CHECK([lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.picker"]);
        unsigned notifyBefore = notifyCount;
        CHECK([application canOpenURL:translateURL]);
        CHECK(originalCanOpenCalls == 0 && notifyCount == notifyBefore);
        CHECK([application openURL:translateURL]);
        CHECK(originalOpenCalls == 0 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        CHECK([application openURL:defaultURL]);
        CHECK(originalOpenCalls == 0 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        CHECK([application openURL:fullURL]);
        CHECK(originalOpenCalls == 0 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        originalBoolResult = YES;
        CHECK([application openURL:diagnoseURL]);
        CHECK(originalOpenCalls == 1 && forwardedURL == diagnoseURL);
        CHECK([application canOpenURL:diagnoseURL]);
        CHECK(originalCanOpenCalls == 1 && forwardedURL == diagnoseURL);
        __block BOOL uiCompletionCalled = NO;
        __block BOOL uiCompletionValue = YES;
        void (^uiCompletion)(BOOL) = ^(BOOL accepted) { uiCompletionCalled = YES; uiCompletionValue = accepted; };
        expectedUICompletion = uiCompletion;
        [application openURL:diagnoseURL options:options completionHandler:uiCompletion];
        CHECK(originalUIAsyncCalls == 1 && forwardedURL == diagnoseURL && forwardedOptions == options);
        CHECK(uiCompletionIdentity && uiCompletionCalled && !uiCompletionValue);
        uiCompletionCalled = NO;
        unsigned uiAsyncBefore = originalUIAsyncCalls;
        [application openURL:translateURL options:options completionHandler:uiCompletion];
        drainMainQueueUntil(^BOOL{ return uiCompletionCalled; });
        CHECK(originalUIAsyncCalls == uiAsyncBefore && uiCompletionValue);
        notifyStatus = 99;
        uiCompletionCalled = NO;
        [application openURL:translateURL options:options completionHandler:uiCompletion];
        drainMainQueueUntil(^BOOL{ return uiCompletionCalled; });
        CHECK(!uiCompletionValue && originalUIAsyncCalls == uiAsyncBefore);
        notifyStatus = NOTIFY_STATUS_OK;

        /* LaunchServices-style methods preserve options, error slots, config, and completion. */
        YuFullScreenTranslateFixtureWorkspace *workspace = [YuFullScreenTranslateFixtureWorkspace new];
        originalBoolResult = YES;
        CHECK([workspace openURL:diagnoseURL withOptions:options]);
        CHECK(originalWorkspaceOptionsCalls == 1 && forwardedURL == diagnoseURL && forwardedOptions == options);
        CHECK([workspace openURL:fullURL withOptions:options]);
        CHECK(originalWorkspaceOptionsCalls == 1 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        NSError *error = nil;
        CHECK([workspace openURL:webURL withOptions:options error:&error]);
        CHECK(originalWorkspaceErrorCalls == 1 && forwardedURL == webURL && forwardedOptions == options);
        CHECK(forwardedErrorSlot == (void *)&error && error == sentinelError);
        error = sentinelError;
        CHECK([workspace openURL:translateURL withOptions:options error:&error]);
        CHECK(originalWorkspaceErrorCalls == 1 && error == nil);
        notifyStatus = 99;
        error = nil;
        CHECK(![workspace openURL:translateURL withOptions:options error:&error]);
        CHECK(originalWorkspaceErrorCalls == 1 && error != nil);
        CHECK([error.domain isEqualToString:@"com.yu.fullscreentranslate.url"]);
        notifyStatus = NOTIFY_STATUS_OK;
        CHECK([workspace openSensitiveURL:diagnoseURL withOptions:options]);
        CHECK(originalSensitiveCalls == 1 && forwardedURL == diagnoseURL && forwardedOptions == options);
        CHECK([workspace openSensitiveURL:fullURL withOptions:options]);
        CHECK(originalSensitiveCalls == 1 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        error = nil;
        CHECK([workspace openSensitiveURL:diagnoseURL withOptions:options error:&error]);
        CHECK(originalSensitiveErrorCalls == 1 && forwardedErrorSlot == (void *)&error && error == sentinelError);
        error = sentinelError;
        CHECK([workspace openSensitiveURL:fullURL withOptions:options error:&error]);
        CHECK(originalSensitiveErrorCalls == 1 && error == nil);

        __block BOOL workspaceCompletionCalled = NO;
        __block NSDictionary *completionInfo = nil;
        __block NSError *completionError = nil;
        void (^workspaceCompletion)(NSDictionary *, NSError *) = ^(NSDictionary *info, NSError *callbackError) {
            workspaceCompletionCalled = YES;
            completionInfo = info;
            completionError = callbackError;
        };
        expectedWorkspaceCompletion = workspaceCompletion;
        [workspace openURL:webURL configuration:configuration completionHandler:workspaceCompletion];
        CHECK(originalWorkspaceAsyncCalls == 1 && forwardedURL == webURL && forwardedConfiguration == configuration);
        CHECK(workspaceCompletionIdentity && completionInfo == sentinelDictionary && completionError == sentinelError);
        unsigned workspaceAsyncBefore = originalWorkspaceAsyncCalls;
        workspaceCompletionCalled = NO;
        [workspace openURL:translateURL configuration:configuration completionHandler:workspaceCompletion];
        drainMainQueueUntil(^BOOL{ return workspaceCompletionCalled; });
        CHECK(originalWorkspaceAsyncCalls == workspaceAsyncBefore);
        CHECK(completionInfo != nil && completionInfo.count == 0 && completionError == nil);
        notifyStatus = 99;
        workspaceCompletionCalled = NO;
        [workspace openURL:translateURL configuration:configuration completionHandler:workspaceCompletion];
        drainMainQueueUntil(^BOOL{ return workspaceCompletionCalled; });
        CHECK(originalWorkspaceAsyncCalls == workspaceAsyncBefore && completionInfo == nil && completionError != nil);
        notifyStatus = NOTIFY_STATUS_OK;

        /* Return-B/c variants install only with verified URL-object and BOOL argument types. */
        unsigned beforePublicBool = hookInstallCount;
        Class boolCClass = addPublicFixture(@"YuFullScreenTranslateFixturePublicBoolC",
            "c@:r@\"NSURL\"rB", (IMP)publicBoolOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(boolCClass);
        CHECK(hookInstallCount == beforePublicBool + 1);
        yu_fullscreentranslate_installSBPublicURLHook(boolCClass);
        CHECK(hookInstallCount == beforePublicBool + 1);
        id boolCObject = [boolCClass new];
        publicBoolOriginalResult = NO;
        CHECK(invokePublicBool(boolCClass, boolCObject, translateURL, YES));
        CHECK(originalPublicBoolCalls == 0 && [lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);
        CHECK(!invokePublicBool(boolCClass, boolCObject, diagnoseURL, NO));
        CHECK(originalPublicBoolCalls == 1 && publicForwardedURL == diagnoseURL && !publicForwardedFlag);
        notifyStatus = 99;
        publicBoolOriginalResult = YES;
        CHECK(invokePublicBool(boolCClass, boolCObject, translateURL, YES));
        CHECK(originalPublicBoolCalls == 2 && publicForwardedURL == translateURL && publicForwardedFlag);
        notifyStatus = NOTIFY_STATUS_OK;
        yu_fullscreentranslate_originalSBOpenPublicBool = NULL;
        Class boolBClass = addPublicFixture(@"YuFullScreenTranslateFixturePublicBoolB",
            "B@:r@\"NSURL\"c", (IMP)publicBoolOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(boolBClass);
        CHECK(hookInstallCount == beforePublicBool + 2);
        CHECK(invokePublicBool(boolBClass, [boolBClass new], fullURL, NO));
        CHECK([lastNotifyName() isEqualToString:@"com.yu.fullscreentranslate.url.full"]);

        /* Fail closed on absent methods, wrong arity, non-object URL, block, non-BOOL flag, and return. */
        unsigned beforeRejects = hookInstallCount;
        yu_fullscreentranslate_installSBPublicURLHook(Nil);
        yu_fullscreentranslate_installSBPublicURLHook(NSObject.class); // selector absent
        Class badArity = addPublicFixture(@"YuFullScreenTranslateFixtureBadArity",
            "v@:r@\"NSURL\"B@", (IMP)publicVoidOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(badArity);
        Class badURL = addPublicFixture(@"YuFullScreenTranslateFixtureBadURL",
            "v@:iB", (IMP)publicVoidOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(badURL);
        Class blockURL = addPublicFixture(@"YuFullScreenTranslateFixtureBlockURL",
            "v@:@?B", (IMP)publicVoidOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(blockURL);
        Class badFlag = addPublicFixture(@"YuFullScreenTranslateFixtureBadFlag",
            "v@:r@\"NSURL\"i", (IMP)publicVoidOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(badFlag);
        Class badReturn = addPublicFixture(@"YuFullScreenTranslateFixtureBadReturn",
            "i@:r@\"NSURL\"B", (IMP)publicVoidOriginal);
        yu_fullscreentranslate_installSBPublicURLHook(badReturn);
        CHECK(hookInstallCount == beforeRejects);

        printf("Production URL hook native fixture: %u checks passed; mock runtime/transport, not device injection.\n", checks);
    }
    return 0;
}
