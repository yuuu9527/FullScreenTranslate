#!/usr/bin/env python3
from pathlib import Path
import plistlib

ROOT = Path(__file__).resolve().parents[1]
service = (ROOT / "Sources/YuFullScreenTranslateService.m").read_text()
overlay = (ROOT / "Sources/YuFullScreenTranslateOverlay.m").read_text()
url_hook = (ROOT / "Hooks/YuFullScreenTranslateURL.xm").read_text()
main_hook = (ROOT / "Hooks/YuFullScreenTranslateMain.xm").read_text()
registration = (ROOT / "URLRegistration/main.m").read_text()
config = (ROOT / "Sources/YuFullScreenTranslateConfig.m").read_text()
makefile = (ROOT / "Makefile").read_text()
build = (ROOT / "build.sh").read_text()
control = (ROOT / "control").read_text()
tweak = (ROOT / "tweak.json").read_text()
workflow = (ROOT / ".github/workflows/build.yml").read_text()

assert 'https://fanyi-api.baidu.com/api/trans/vip/translate' in service
assert '#import <Vision/Vision.h>' in service and 'VNRecognizeTextRequest' in service
assert 'Vision 本地文字识别失败' in service
assert 'CGBitmapContextCreate' in service and 'kCGImageAlphaPremultipliedLast' in service
assert 'VNRequestTextRecognitionLevelFast' in service
assert 'yu_fullscreentranslate_ocrLanguagesForDirection' in service
assert 'VNRecognizeTextRequestRecognitionLevelAccurate' not in service
assert 'UIImageJPEGRepresentation' not in service
assert 'SBDefaultScreenshotProvider' not in service
assert 'dlsym(RTLD_DEFAULT, "_UICreateScreenUIImage")' in service
assert 'if (![NSThread isMainThread])' in service
assert service.index('UIImage *image = [self yu_fullscreentranslate_captureScreenshot];') < service.index('[self yu_fullscreentranslate_showHUD:@"正在识别屏幕文字..."]')
assert 'progress:^(NSString *message)' in service and '已识别 %lu 行，正在联网翻译...' in service
assert 'completion(lines, errorMessage);' in service and '单条OCR文字超过百度通用文本翻译单次请求限制' in service
assert '[self.alertWindow makeKeyAndVisible];' in service
assert '[_hudWindow makeKeyAndVisible];' in service
assert 'alertWindow = nil;' in service
assert 'label.numberOfLines = 2;' in service
assert 'multipart/form-data' not in service
assert 'api/trans/sdk/picture' not in service
assert 'request.HTTPBody = [bodyString dataUsingEncoding:NSUTF8StringEncoding]' in service
assert 'NSURLSessionTaskDelegate' in service and 'willPerformHTTPRedirection' in service
assert 'URLSession *session = [NSURLSession sessionWithConfiguration:sessionConfig delegate:self delegateQueue:nil]' in service
assert 'yu_fullscreentranslate_handleTrigger];' in url_hook
assert 'yu_fullscreentranslate_handleTrigger;' in (ROOT / 'Sources/YuFullScreenTranslateService.h').read_text()
assert 'applicationOpenURL:publicURLsOnly:' in url_hook
assert 'yu_fullscreentranslate_installSBPublicURLHook' in url_hook
assert 'method_copyReturnType' in url_hook and 'method_copyArgumentType' in url_hook
assert 'applicationOpenURL:' in url_hook and 'openURL:options:completionHandler:' in url_hook
assert 'openURL:withOptions:error:' in url_hook and 'openURL:configuration:completionHandler:' in url_hook
assert '_dyld_register_func_for_add_image' in url_hook and 'UIApplicationDidFinishLaunchingNotification' in url_hook
assert 'notify_register_dispatch' in url_hook and 'com.yu.fullscreentranslate.url.full' in url_hook
assert 'UIApplicationLaunchOptionsURLKey' in registration
assert 'openURL:(NSURL *)url' in registration
assert '未被 SpringBoard 插件拦截' in registration and '不截图、不识别、不发送' in registration
registration_info = plistlib.loads((ROOT / 'URLRegistration/Info.plist').read_bytes())
assert registration_info.get('SBAppTags') == ['hidden']
assert 'yufullscreentranslate' in str(registration_info.get('CFBundleURLTypes', []))
assert 'notify_post' not in registration
assert 'com.wkk.onestepx' in (ROOT / 'YuFullScreenTranslate.plist').read_text()
for removed in ('WithFloatingResult', 'showFloatingResult', 'showResultAsFloating', 'url.float'):
    assert removed not in service + overlay + url_hook, f'removed floating feature returned: {removed}'
assert '%hook' not in main_hook
assert 'triggerMode' not in service + config + main_hook
assert 'UITapGestureRecognizer' not in service and 'installTriggersOnWindow' not in service + main_hook
assert 'allowBaiduTextTranslation' in config and 'defaultValue:@(NO)' in config
assert '_showTranslationText = YES;' in overlay
assert '_translationLayer.hidden = !_showTranslationText || _lineViews.count == 0;' in overlay
assert 'yu_fullscreentranslate_shouldOverlayText' in overlay
assert 'yu_fullscreentranslate_shouldSkipOCRText' in service
assert 'statusRegion:statusRegion' in service
assert 'python3 ci/test-content-filter.py --run' in workflow
assert 'alpha:0.80' in overlay
assert 'CGFloat barH = 42.0;' in overlay
assert 'bar.layer.cornerCurve = kCACornerCurveContinuous;' in overlay
assert 'glass.frame = bar.bounds;' in overlay
assert 'YuFullScreenTranslateGlass' in overlay
assert 'setTitle:@"复制"' in overlay
assert 'setTitle:@"显示原文"' in overlay
assert 'setTitle:@"完成"' in overlay
assert 'setTitle:@"悬浮"' not in overlay
assert 'Vision ImageIO' in makefile
assert 'set -- roothide' in build and 'rootless' not in build and 'rootful' not in build
assert 'yu_fullscreentranslate_cleanCredential' in service
assert '密钥内容不会显示' in service
assert 'Version: 5.5.0' in control
assert 'yu_fullscreentranslate_signatureQueryForText' in service
assert 'yu_fullscreentranslate_shouldRetryCanonicalSignatureForText' in service
assert 'signatureQuery:rawQuery' in service and 'allowCanonicalRetry:YES' in service
assert 'signatureQuery:canonicalQuery' in service and 'allowCanonicalRetry:NO' in service
assert 'signatureQuery' in service and 'request.HTTPBody' in service
assert 'initWithWindowScene' in service and 'yu_fullscreentranslate_activeScene' in service
assert 'initWithWindowScene' in overlay
assert 'initWithWindowScene' in registration
assert '"minimum_ios": "15.0"' in tweak
assert 'roothide/theos' in workflow and 'build.sh "${{ matrix.build_variant }}"' in workflow
assert 'runs-on: macos-15' in workflow and 'brew install dpkg ldid' in workflow
assert 'TARGET_CODESIGN_FLAGS=-S -Hsha256' in workflow
assert 'version >= 0x20400' in (ROOT / 'ci/verify-package.py').read_text()
assert 'GITHUB_RUN_NUMBER' in workflow
assert 'yufullscreentranslate' in (ROOT / 'URLRegistration/Info.plist').read_text()

settings_path = ROOT / 'YuFullScreenTranslatePrefs/Resources/YuFullScreenTranslateRoot.plist'
with settings_path.open('rb') as f:
    settings = plistlib.load(f)
items = settings['items']
consent = next(i for i in items if i.get('key') == 'allowBaiduTextTranslation')
assert consent['default'] is False
assert not any(item.get('key') == 'triggerMode' for item in items)
assert any('yufullscreentranslate://translate' in item.get('footerText', '') for item in items)
print('PASS: Vision OCR; text-only HTTPS consent; translation auto-expands in-place; hidden URL registration helper; Roothide metadata')

picker = (ROOT/'Sources/YuFullScreenTranslatePicker.m').read_text()
lens = (ROOT/'Sources/YuFullScreenTranslateLensController.m').read_text()
glass = (ROOT/'Sources/YuFullScreenTranslateGlass.m').read_text()
assert 'url.picker' in url_hook and 'yu_fullscreentranslate_handlePicker' in url_hook
assert 'yufullscreentranslate://picker' in settings_path.read_text()
assert service.count('[self yu_fullscreentranslate_captureScreenshot]') == 1
assert 'if (!picker && ![self yu_fullscreentranslate_checkTranslation]) return;' in service
choose = service.split('- (void)yu_fullscreentranslate_choose:',1)[1].split('- (void)yu_fullscreentranslate_startTranslation:',1)[0]
branch = choose.split('if (choice != YuFullScreenTranslateChoiceTranslate)')[0]
assert 'YuFullScreenTranslateLensController alloc' in branch and 'yu_fullscreentranslate_startTranslation' not in branch
assert 'if (![self yu_fullscreentranslate_checkTranslation]) return;' in choose
assert 'yu_fullscreentranslate_startTranslation:image statusRegion:statusRegion' in choose
assert 'YuFullScreenTranslateGlass' in picker and 'YuFullScreenTranslateGlass' in lens
for bad in ('VNRecognize','NSURLSession','_UICreateScreenUIImage','openURL:', 'UIImageWriteToSavedPhotosAlbum'):
    assert bad not in picker+lens+glass, bad
for text in ('[self.view addGestureRecognizer:pinch]', '[self.view addGestureRecognizer:pan]',
             'exit.numberOfTapsRequired = 2', 'yu_fullscreentranslate_outsideLens(', 'pan.maximumNumberOfTouches = 1',
             '_closeHandler = [onClose copy]', 'UIPasteboard.generalPasteboard.image = composed'):
    assert text in lens, text
assert 'closeButton' not in lens and 'zoomLabel' not in lens
assert 'Metal MetalKit' in makefile and 'com.yu.freezelens' not in control
assert 'yufreezelens://' not in (url_hook+service+lens+picker).lower()
print('PASS: single capture, exclusive picker, standalone lens, global gestures, consent gates')
