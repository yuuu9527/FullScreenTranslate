#import <UIKit/UIKit.h>
#import <notify.h>

static BOOL yu_fullscreentranslate_isTranslationURL(NSURL *url) {
    return [url.scheme.lowercaseString isEqualToString:@"yufullscreentranslate"] &&
        [url.host.lowercaseString isEqualToString:@"translate"];
}

static BOOL yu_fullscreentranslate_forwardURL(NSURL *url) {
    if (!yu_fullscreentranslate_isTranslationURL(url)) return NO;
    NSURLComponents *components = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    BOOL fullScreen = NO;
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name.lowercaseString isEqualToString:@"mode"] &&
            [item.value.lowercaseString isEqualToString:@"full"]) {
            fullScreen = YES;
        }
    }
    const char *name = fullScreen
        ? "com.yu.fullscreentranslate.url.full"
        : "com.yu.fullscreentranslate.url.float";
    return notify_post(name) == NOTIFY_STATUS_OK;
}

@interface YuFullScreenTranslateRegistrationDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation YuFullScreenTranslateRegistrationDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSURL *launchURL = options[UIApplicationLaunchOptionsURLKey];
    if (launchURL && yu_fullscreentranslate_forwardURL(launchURL)) {
        return YES;
    }

    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *controller = [[UIViewController alloc] init];
    controller.view.backgroundColor = UIColor.systemBackgroundColor;
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(controller.view.bounds, 28, 40)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    label.text = @"这是全屏翻译的 URL 注册入口。正常情况下链接会由已注入的 SpringBoard 插件直接处理。若此页由链接打开，请确认已安装新版、启用 SpringBoard 注入并注销设备。此辅助入口只转发触发命令，不截屏或发送内容。";
    [controller.view addSubview:label];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
    (void)application;
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    (void)application;
    (void)options;
    return yu_fullscreentranslate_forwardURL(url);
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(YuFullScreenTranslateRegistrationDelegate.class));
    }
}
