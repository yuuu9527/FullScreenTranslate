#!/usr/bin/env python3
from pathlib import Path
import hashlib
import plistlib
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
packages = sorted((ROOT / 'packages').glob('*.deb'))
assert len(packages) == 1, f'expected one deb, found {len(packages)}'
deb = packages[0]

def field(name):
    return subprocess.check_output(['dpkg-deb', '-f', str(deb), name], text=True).strip()

assert field('Package') == 'com.yu.fullscreentranslate'
assert field('Version').startswith('5.5.0-'), field('Version')
assert field('Architecture') == 'iphoneos-arm64e', field('Architecture')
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
def verify_sha256_macho(path):
    data = path.read_bytes()
    magic_be = struct.unpack_from('>I', data, 0)[0]
    if magic_be == 0xCAFEBABE:
        count = struct.unpack_from('>I', data, 4)[0]
        slices = []
        for index in range(count):
            cpu, subtype, offset, size, align = struct.unpack_from('>IIIII', data, 8 + index * 20)
            slices.append((cpu, data[offset:offset + size]))
    elif magic_be == 0xCAFEBABF:
        count = struct.unpack_from('>I', data, 4)[0]
        slices = []
        for index in range(count):
            cpu, subtype, offset, size, align = struct.unpack_from('>IIQQII', data, 8 + index * 32)
            slices.append((cpu, data[offset:offset + size]))
    else:
        slices = [(0, data)]

    assert slices, f'no Mach-O slices: {path}'
    for cpu, image in slices:
        raw_magic = struct.unpack_from('<I', image, 0)[0]
        if raw_magic in (0xFEEDFACE, 0xFEEDFACF):
            endian = '<'
        elif struct.unpack_from('>I', image, 0)[0] in (0xFEEDFACE, 0xFEEDFACF):
            endian = '>'
        else:
            raise AssertionError(f'not a Mach-O slice: {path}')
        is64 = struct.unpack_from(endian + 'I', image, 0)[0] == 0xFEEDFACF
        command_count = struct.unpack_from(endian + 'I', image, 16)[0]
        cursor = 32 if is64 else 28
        signature = None
        for _ in range(command_count):
            command, command_size = struct.unpack_from(endian + 'II', image, cursor)
            if command == 0x1D:  # LC_CODE_SIGNATURE
                signature = struct.unpack_from(endian + 'II', image, cursor + 8)
            assert command_size >= 8
            cursor += command_size
        assert signature, f'missing LC_CODE_SIGNATURE: {path} cpu={cpu:#x}'
        sig_offset, sig_size = signature
        superblob = image[sig_offset:sig_offset + sig_size]
        sb_magic, sb_length, blob_count = struct.unpack_from('>III', superblob, 0)
        assert sb_magic == 0xFADE0CC0 and sb_length <= len(superblob), f'invalid signature superblob: {path}'
        sha256_code_directories = 0
        assert 12 + blob_count * 8 <= sb_length, f'invalid signature blob index: {path}'
        for index in range(blob_count):
            blob_type, blob_offset = struct.unpack_from('>II', superblob, 12 + index * 8)
            blob_magic, blob_length = struct.unpack_from('>II', superblob, blob_offset)
            if blob_magic != 0xFADE0C02:  # CodeDirectory, primary or alternate
                continue
            assert blob_offset + blob_length <= sb_length, f'truncated CodeDirectory: {path}'
            code_directory = superblob[blob_offset:blob_offset + blob_length]
            version = struct.unpack_from('>I', code_directory, 8)[0]
            hash_offset, code_slots, code_limit = (
                struct.unpack_from('>I', code_directory, 16)[0],
                struct.unpack_from('>I', code_directory, 28)[0],
                struct.unpack_from('>I', code_directory, 32)[0],
            )
            hash_size, hash_type, page_exponent = code_directory[36], code_directory[37], code_directory[39]
            if hash_type != 2:
                continue
            assert version >= 0x20400, (
                f'iOS-compatible extended CodeDirectory v0x20400 required: {path}, '
                f'cpu={cpu:#x}, version={version:#x}')
            assert hash_size == 32, f'SHA-256 CodeDirectory required: {path}, cpu={cpu:#x}'
            page_size = 1 << page_exponent
            assert code_limit <= sig_offset and code_slots == (code_limit + page_size - 1) // page_size
            assert hash_offset + code_slots * hash_size <= len(code_directory)
            for slot in range(code_slots):
                start = slot * page_size
                end = min(start + page_size, code_limit)
                expected = hashlib.sha256(image[start:end]).digest()
                stored = code_directory[hash_offset + slot * hash_size:hash_offset + (slot + 1) * hash_size]
                assert stored == expected, f'CodeDirectory page hash mismatch: {path}, cpu={cpu:#x}, slot={slot}'
            sha256_code_directories += 1
        assert sha256_code_directories, f'missing valid SHA-256 CodeDirectory: {path} cpu={cpu:#x}'

with tempfile.TemporaryDirectory() as directory:
    subprocess.check_call(['dpkg-deb', '-x', str(deb), directory])
    info = Path(directory) / 'Applications/YuFullScreenTranslateRegistration.app/Info.plist'
    data = plistlib.loads(info.read_bytes())
    schemes = [scheme for item in data.get('CFBundleURLTypes', []) for scheme in item.get('CFBundleURLSchemes', [])]
    assert 'yufullscreentranslate' in schemes
    assert data.get('CFBundleDisplayName') == '全屏翻译 URL 诊断'
    assert data.get('SBAppTags') == ['hidden'], 'URL registration helper must not show a home-screen icon'
    assert float(data.get('MinimumOSVersion', '0')) >= 15.0
    hook_filter = Path(directory) / 'Library/MobileSubstrate/DynamicLibraries/YuFullScreenTranslate.plist'
    filter_data = plistlib.loads(hook_filter.read_bytes())
    hosts = filter_data['Filter']['Bundles']
    for host in ('com.apple.springboard', 'com.apple.shortcuts', 'com.apple.ActionKit', 'com.wkk.onestepx'):
        assert host in hosts, f'missing URL host injection filter: {host}'
    dylib = Path(directory) / 'Library/MobileSubstrate/DynamicLibraries/YuFullScreenTranslate.dylib'
    preference_executable = Path(directory) / 'Library/PreferenceBundles/YuFullScreenTranslatePrefs.bundle/YuFullScreenTranslatePrefs'
    registration_executable = Path(directory) / 'Applications/YuFullScreenTranslateRegistration.app/YuFullScreenTranslateRegistration'
    for executable in (dylib, preference_executable, registration_executable):
        verify_sha256_macho(executable)
    assert list(dylib.parent.glob('*.dylib')) == [dylib]
    assert 'freezelens' not in field('Depends').lower()
    blob = dylib.read_bytes()
    assert b'yufreezelens://' not in blob.lower() and b'com.yu.freezelens' not in blob.lower()
    assert struct.unpack_from('>II',blob)==(0xCAFEBABE,2)
    assert {struct.unpack_from('>I',blob,12+i*20)[0]&0xffffff for i in (0,1)} == {0,2}
    for i in (0,1):
        off, size = struct.unpack_from('>II',blob,16+i*20)
        part = blob[off:off+size]
        for marker in (b'YuFullScreenTranslateLensController', b'YuFullScreenTranslatePicker', b'YuFullScreenTranslateGlass',
                       b'YuFullScreenTranslateLensGlassView', b'com.yu.fullscreentranslate.url.picker', b'MetalKit.framework',
                       b'yu_fullscreentranslate_handlePicker',b'yu_fullscreentranslate_lens_pinchLens:', b'yu_fullscreentranslate_handleTrigger'):
            assert marker in part, marker
    print('PASS: independent arm64+arm64e picker and lens inside single translate dylib')
    for marker in (b'applicationOpenURL:', b'applicationOpenURL:publicURLsOnly:',
                   b'openURL:options:completionHandler:',
                   b'openURL:withOptions:error:', b'com.yu.fullscreentranslate.url.full'):
        assert marker in blob, f'missing URL hook marker: {marker!r}'
    registration_blob = registration_executable.read_bytes()
    assert b'notify_post' not in registration_blob, 'diagnostic helper must not silently claim dispatch success'
    assert b'https://fanyi-api.baidu.com/api/trans/vip/translate' in blob
    assert b'api/trans/sdk/picture' not in blob
    assert b'multipart/form-data' not in blob
print(f'PASS: {deb.name} ({field("Version")}, {field("Architecture")}), URL helper and text-only HTTPS endpoint verified')
