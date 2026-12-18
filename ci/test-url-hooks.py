#!/usr/bin/env python3
"""Build and run the actual URL-hook functions in an owned macOS runtime fixture.

This is a native macOS regression fixture, not an injection/device test. On other
platforms it performs structural checks and generates the same fixture source,
but deliberately does not execute its mocked Objective-C runtime logic.
"""
from __future__ import annotations

import argparse
import pathlib
import platform
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
HOOK_PATH = ROOT / "Hooks" / "YuFullScreenTranslateURL.xm"
SCAFFOLD_PATH = ROOT / "ci" / "url-hook-fixture.mm"
MARKER = "/* PRODUCTION_URL_HOOKS_INSERTED_HERE */"


def production_body() -> str:
    source = HOOK_PATH.read_text()
    assert source.count("static const char *yu_fullscreentranslate_skipQualifiers(") == 1
    assert source.index("yu_fullscreentranslate_skipQualifiers(") < source.index(
        "static void yu_fullscreentranslate_installSBPublicURLHook(")
    assert source.count("yu_fullscreentranslate_installSBPublicURLHook(springBoard);") == 1
    assert "method_getNumberOfArguments(method) != 4" in source
    for required in (
        "method_copyReturnType(method)",
        "method_copyArgumentType(method, 0)",
        "method_copyArgumentType(method, 1)",
        "method_copyArgumentType(method, 2)",
        "method_copyArgumentType(method, 3)",
        "yu_fullscreentranslate_isObjectType(urlArgument)",
        "yu_fullscreentranslate_isBoolType(boolArgument)",
        "free(urlArgument);",
        "yu_fullscreentranslate_originalSBOpenPublicVoid(self, selector, url, publicOnly)",
        "yu_fullscreentranslate_originalSBOpenPublicBool(self, selector, url, publicOnly)",
    ):
        assert required in source, f"production safety contract missing: {required}"

    # Lifecycle uses UIKit/dyld/notify registration; only hook bodies and installer
    # are compiled here. Their service/transport/runtime boundaries are shims below.
    body = source.split("static BOOL yu_fullscreentranslate_scanPending;", 1)[0]
    replacements = {
        "#import <UIKit/UIKit.h>": "",
        "#import <objc/runtime.h>": "",
        "#import <substrate.h>": "",
        "#import <string.h>": "",
        "#import <stdlib.h>": "",
        "#import <notify.h>": "",
        "#import <mach-o/dyld.h>": "",
        '#import "YuFullScreenTranslateService.h"': "",
    }
    for old, new in replacements.items():
        body = body.replace(old, new)
    body = body.replace(
        '[NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]',
        "fixtureIsSpringBoard()",
    )
    assert body.count("NSClassFromString(") == 3
    body = body.replace("NSClassFromString(", "yu_fullscreentranslate_fixtureClass(")
    assert "NSClassFromString(" not in body
    assert "%ctor" not in body
    return body


def generate(destination: pathlib.Path) -> pathlib.Path:
    scaffold = SCAFFOLD_PATH.read_text()
    assert scaffold.count(MARKER) == 1
    output = scaffold.replace(MARKER, production_body())
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(output)
    return destination


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", action="store_true", help="on macOS, compile and execute the native fixture")
    parser.add_argument("--emit", type=pathlib.Path, help="also retain generated Objective-C++ fixture source")
    args = parser.parse_args()

    # Python-side checks cover source extraction and intended native regression coverage only.
    fixture_support = SCAFFOLD_PATH.read_text()
    for case in (
        "yufullscreentranslate://translate",
        "yufullscreentranslate://translate?mode=full",
        "yufullscreentranslate://translate?mode=float",
        "yufullscreentranslate://diagnose",
        "applicationOpenURL:publicURLsOnly:",
        "YuFullScreenTranslateFixtureBadArity",
        "YuFullScreenTranslateFixtureBadURL",
        "YuFullScreenTranslateFixtureBlockURL",
        "YuFullScreenTranslateFixtureBadFlag",
        "YuFullScreenTranslateFixtureBadReturn",
        "repeated scan is idempotent",
        "forwardedErrorSlot == (void *)&error",
        "workspaceCompletionIdentity",
        "uiCompletionIdentity",
    ):
        assert case in fixture_support, f"fixture coverage missing: {case}"
    body = production_body()

    if args.emit:
        fixture = generate(args.emit.resolve())
        print(f"Generated production-based native fixture: {fixture}")
        workdir = fixture.parent
        source_path = fixture
    else:
        tempdir = tempfile.TemporaryDirectory(prefix="yu-fullscreen-url-hooks-")
        workdir = pathlib.Path(tempdir.name)
        source_path = generate(workdir / "url-hook-fixture.mm")

    print(f"PASS: extracted {len(body.splitlines())} production hook/installer lines; structural checks passed")
    if not args.run:
        print("Native runtime fixture not executed (use --run on macOS/Xcode).")
        if not args.emit:
            tempdir.cleanup()
        return 0
    if platform.system() != "Darwin":
        print("SKIP: native mocked-runtime fixture requires macOS/Xcode; no mocked logic was run.")
        if not args.emit:
            tempdir.cleanup()
        return 0

    executable = workdir / "url-hook-fixture"
    command = [
        "xcrun", "clang++", "-std=c++17", "-fobjc-arc", "-Wall", "-Wextra", "-Werror",
        str(source_path), "-framework", "Foundation", "-o", str(executable),
    ]
    print("Compile:", " ".join(command))
    subprocess.run(command, cwd=ROOT, check=True)
    subprocess.run([str(executable)], cwd=ROOT, check=True)
    if not args.emit:
        tempdir.cleanup()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
