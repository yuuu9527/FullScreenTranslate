#!/usr/bin/env python3
"""Check production filtering/toggle wiring; on macOS run actual functions and toggle method.

No capture, OCR, networking or UIKit rendering is simulated as a device test.
"""
from pathlib import Path
import argparse
import platform
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CONTENT = ROOT / 'Sources/YuFullScreenTranslateContent.m'
HEADER = ROOT / 'Sources/YuFullScreenTranslateContent.h'
OVERLAY = ROOT / 'Sources/YuFullScreenTranslateOverlay.m'
SCAFFOLD = ROOT / 'ci/content-filter-fixture.m'
MARKER = '/* PRODUCTION_SOURCE_TOGGLE_INSERTED_HERE */'


def checks_and_toggle():
    content = CONTENT.read_text()
    service = (ROOT / 'Sources/YuFullScreenTranslateService.m').read_text()
    overlay = OVERLAY.read_text()
    for name in ('normalizedStatusBarRegion', 'shouldSkipOCRText', 'shouldOverlayText'):
        assert 'yu_fullscreentranslate_' + name in HEADER.read_text()
        assert 'yu_fullscreentranslate_' + name in content
    assert '#import "YuFullScreenTranslateContent.h"' in service
    assert '#import "YuFullScreenTranslateContent.h"' in overlay
    assert service.index('statusManager = scene.statusBarManager') < service.index(
        'dispatch_async(dispatch_get_global_queue(')
    assert 'statusRegion:statusRegion' in service
    assert service.index('shouldSkipOCRText(text, box, statusRegion)') < service.index(
        '[lines addObject:line];')
    assert 'completion(@[], nil);' in service
    assert 'if (!lines)' in service
    assert 'if (!yu_fullscreentranslate_shouldOverlayText(line.src, line.dst, line.translationAvailable)) continue;' in overlay
    assert '_translationLayer = dim;' in overlay
    assert 'line.dst : _line.src' not in overlay
    assert 'if (!_showsTranslation) return;' in overlay
    assert 'dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.12]' in overlay
    signature = '- (void)yu_fullscreentranslate_toggleText {'
    assert overlay.count(signature) == 1
    method = overlay[overlay.index(signature):overlay.index('\n- (void)yu_fullscreentranslate_copyAll')].strip()
    assert '_translationLayer.hidden = !_showTranslationText || _lineViews.count == 0;' in method
    assert 'view.showsTranslation = YES;' in method
    for forbidden in ('_screenshotView', '_contentView', '_line.src', 'removeFromSuperview'):
        assert forbidden not in method, forbidden
    # The satisfied visual baseline must remain unchanged by this release.
    assert 'CGFloat barH = 42.0;' in overlay
    assert 'constraintEqualToConstant:236.0' in overlay
    assert 'glass.frame = bar.bounds;' in overlay
    assert '[UIColor colorWithWhite:0.24 alpha:0.80]' in overlay
    scaffold = SCAFFOLD.read_text()
    assert scaffold.count(MARKER) == 1
    for case in ('TestStatusBarAndBody', 'TestTextEligibility', 'TestOriginalScreenshotToggle'):
        assert case in scaffold
    print('PASS: production filter integration, original-screenshot toggle, visual baseline contracts')
    return method


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--run', action='store_true')
    args = parser.parse_args()
    method = checks_and_toggle()
    if not args.run:
        print('Native Foundation/CoreGraphics fixture not executed (use --run on macOS).')
        return
    if platform.system() != 'Darwin':
        print('SKIP: native fixture requires macOS; no native behavior test was run.')
        return
    with tempfile.TemporaryDirectory(prefix='yu-fullscreen-content-') as directory:
        source = Path(directory) / 'content-fixture.m'
        source.write_text(SCAFFOLD.read_text().replace(MARKER, method))
        executable = Path(directory) / 'content-fixture'
        subprocess.run(['xcrun', 'clang', '-fobjc-arc', '-fblocks', '-Wall', '-Wextra', '-Werror',
                        '-I' + str(ROOT / 'Sources'), str(CONTENT), str(source),
                        '-framework', 'Foundation', '-framework', 'CoreGraphics',
                        '-o', str(executable)], check=True)
        subprocess.run([str(executable)], check=True)


if __name__ == '__main__':
    main()
