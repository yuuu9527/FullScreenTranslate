#!/usr/bin/env python3
from pathlib import Path
import plistlib
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
packages = sorted((ROOT / 'packages').glob('*.deb'))
assert len(packages) == 1, f'expected one deb, found {len(packages)}'
deb = packages[0]

def field(name):
    return subprocess.check_output(['dpkg-deb', '-f', str(deb), name], text=True).strip()

assert field('Package') == 'com.yu.fullscreentranslate'
assert field('Version').startswith('5.3.0-'), field('Version')
assert field('Architecture').startswith('iphoneos-arm'), field('Architecture')
assert 'mobilesubstrate' in field('Depends') and 'preferenceloader' in field('Depends')
contents = subprocess.check_output(['dpkg-deb', '-c', str(deb)], text=True)
for path in (
    'YuFullScreenTranslate.dylib',
    'YuFullScreenTranslate.plist',
    'YuFullScreenTranslatePrefs.bundle/YuFullScreenTranslatePrefs',
    'Applications/YuFullScreenTranslateRegistration.app/Info.plist',
    'Applications/YuFullScreenTranslateRegistration.app/YuFullScreenTranslateRegistration',
):
    assert path in contents, f'missing packaged file: {path}'
with tempfile.TemporaryDirectory() as directory:
    subprocess.check_call(['dpkg-deb', '-x', str(deb), directory])
    info = Path(directory) / 'Applications/YuFullScreenTranslateRegistration.app/Info.plist'
    data = plistlib.loads(info.read_bytes())
    schemes = [scheme for item in data.get('CFBundleURLTypes', []) for scheme in item.get('CFBundleURLSchemes', [])]
    assert 'yufullscreentranslate' in schemes
    assert 'hidden' in data.get('SBAppTags', [])
    assert float(data.get('MinimumOSVersion', '0')) >= 15.0
    dylib = Path(directory) / 'Library/MobileSubstrate/DynamicLibraries/YuFullScreenTranslate.dylib'
    blob = dylib.read_bytes()
    assert b'https://fanyi-api.baidu.com/api/trans/vip/translate' in blob
    assert b'api/trans/sdk/picture' not in blob
    assert b'multipart/form-data' not in blob
print(f'PASS: {deb.name} ({field("Version")}, {field("Architecture")}), URL helper and text-only HTTPS endpoint verified')
