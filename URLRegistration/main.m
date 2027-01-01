#import <UIKit/UIKit.h>

static BOOL yu_fullscreentranslate_isURL(NSURL *url) {
    return [url.scheme.lowercaseString isEqualToString:@"yufullscreentranslate"] && url.host.length > 0;
}

static UIWindowScene *yu_fullscreentranslate_registrationScene(void) {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        if (windowScene.screen != UIScreen.mainScreen) continue;
        if (windowScene.activationState == UISceneActivationStateForegroundActive) return windowScene;
        if (!fallback && windowScene.activationState == UISceneActivationStateForegroundInactive) fallback = windowScene;
    }
    return fallback;
}

@interface YuFullScreenTranslateRegistrationDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
- (void)yu_fullscreentranslate_showDiagnosticForURL:(NSURL *)url;
@end

@implementation YuFullScreenTranslateRegistrationDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)application;
    NSURL *launchURL = options[UIApplicationLaunchOptionsURLKey];
    if (launchURL) [self yu_fullscreentranslate_showDiagnosticForURL:launchURL];
    return YES;
}

- (BOOL)application:(UIApplication *)application openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    (void)application;
    (void)options;
    if (!yu_fullscreentranslate_isURL(url)) return NO;
    [self yu_fullscreentranslate_showDiagnosticForURL:url];
    return YES;
}

- (void)yu_fullscreentranslate_showDiagnosticForURL:(NSURL *)url {
    UIWindowScene *scene = yu_fullscreentranslate_registrationScene();
    self.window = scene ? [[UIWindow alloc] initWithWindowScene:scene]
                        : [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.windowLevel = UIWindowLevelAlert;
    UIViewController *controller = [[UIViewController alloc] init];
    controller.view.backgroundColor = UIColor.systemBackgroundColor;

    UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(controller.view.bounds, 28, 40)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    BOOL translationURL = [url.host.lowercaseString isEqualToString:@"translate"] || [url.host.lowercaseString isEqualToString:@"picker"];
    label.text = translationURL
        ? @"URL 已到达全屏翻译注册 App，但未被 SpringBoard 插件拦截。\n\n这不是翻译结果。请把此诊断页截图发回：它证明 URL scheme 已注册、OneStepX/系统已把链接送到这里；接下来要查 SpringBoard tweak 是否真实加载，以及 URL Hook 是否安装。\n\n当前不截图、不识别、不发送任何内容。"
        : @"URL 注册入口可正常打开。\n\n此页面只确认系统能解析 yufullscreentranslate:// scheme；它不代表 SpringBoard 插件已注入。请返回 OneStepX，再执行 yufullscreentranslate://translate：若随后出现本诊断页，说明 SpringBoard Hook 没有拦截。\n\n当前不截图、不识别、不发送任何内容。";
    [controller.view addSubview:label];
    self.window.rootViewController = controller;
    [self.window makeKeyAndVisible];
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass(YuFullScreenTranslateRegistrationDelegate.class));
    }
}
