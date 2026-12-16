#!/usr/bin/env python3
from pathlib import Path
import plistlib

ROOT = Path(__file__).resolve().parents[1]
service = (ROOT / "Sources/YuFullScreenTranslateService.m").read_text()
overlay = (ROOT / "Sources/YuFullScreenTranslateOverlay.m").read_text()
config = (ROOT / "Sources/YuFullScreenTranslateConfig.m").read_text()
makefile = (ROOT / "Makefile").read_text()
build = (ROOT / "build.sh").read_text()
control = (ROOT / "control").read_text()
tweak = (ROOT / "tweak.json").read_text()
workflow = (ROOT / ".github/workflows/build.yml").read_text()

assert 'https://fanyi-api.baidu.com/api/trans/vip/translate' in service
assert '#import <Vision/Vision.h>' in service and 'VNRecognizeTextRequest' in service
assert 'VNRequestTextRecognitionLevelAccurate' in service
assert 'VNRecognizeTextRequestRecognitionLevelAccurate' not in service
assert 'UIImageJPEGRepresentation' not in service
assert 'SBDefaultScreenshotProvider' not in service
assert 'dlsym(RTLD_DEFAULT, "_UICreateScreenUIImage")' in service
assert 'if (![NSThread isMainThread])' in service
assert service.index('UIImage *image = [self yu_fullscreentranslate_captureScreenshot];') < service.index('[self yu_fullscreentranslate_showHUD:@"翻译中..."];')
assert 'multipart/form-data' not in service
assert 'api/trans/sdk/picture' not in service
assert 'request.HTTPBody = [bodyString dataUsingEncoding:NSUTF8StringEncoding]' in service
assert 'NSURLSessionTaskDelegate' in service and 'willPerformHTTPRedirection' in service
assert 'URLSession *session = [NSURLSession sessionWithConfiguration:sessionConfig delegate:self delegateQueue:nil]' in service
assert 'allowBaiduTextTranslation' in config and 'defaultValue:@(NO)' in config
assert '_showTranslationText = YES;' in overlay
assert 'view.showsTranslation = _showTranslationText;' in overlay
assert 'alpha:1.0' in overlay
assert 'MAX(screenW / imgW, screenH / imgH)' in overlay
assert 'Vision ImageIO' in makefile
assert 'set -- roothide' in build and 'rootless' not in build and 'rootful' not in build
assert 'Version: 5.3.0' in control
assert '"minimum_ios": "15.0"' in tweak
assert 'roothide/theos' in workflow and 'build.sh "${{ matrix.build_variant }}"' in workflow
assert 'ldid2 /usr/local/bin/ldid' in workflow
assert 'hash_type == 2 and hash_size == 32' in (ROOT / 'ci/verify-package.py').read_text()
assert 'BASE_VERSION=' in workflow and '${BASE_VERSION}-${GITHUB_RUN_NUMBER}' in workflow
assert 'yufullscreentranslate' in (ROOT / 'URLRegistration/Info.plist').read_text()

settings_path = ROOT / 'YuFullScreenTranslatePrefs/Resources/YuFullScreenTranslateRoot.plist'
with settings_path.open('rb') as f:
    settings = plistlib.load(f)
items = settings['items']
consent = next(i for i in items if i.get('key') == 'allowBaiduTextTranslation')
assert consent['default'] is False
print('PASS: on-device Vision OCR; text-only HTTPS API; default-off consent; opaque original-position overlay; Roothide metadata and URL registration')
