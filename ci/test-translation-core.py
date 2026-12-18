#!/usr/bin/env python3
"""Build and run the production translation batching/matching methods in a Foundation fixture.

The fixture copies the selected method bodies from Sources/YuFullScreenTranslateService.m
at test-generation time.  Its sendTextQuery implementation is programmable and never
opens a network connection, captures a screen, or invokes OCR.  On non-macOS hosts,
--run intentionally performs structural/source checks only and does not claim a native
Objective-C result.
"""
from __future__ import annotations

import argparse
import pathlib
import platform
import shlex
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
SERVICE_PATH = ROOT / "Sources" / "YuFullScreenTranslateService.m"
SCAFFOLD_PATH = ROOT / "ci" / "translation-core-fixture.m"
MARKER = "/* PRODUCTION_TRANSLATION_METHODS_INSERTED_HERE */"

METHOD_SIGNATURES = (
    "- (void)yu_fullscreentranslate_translateLines:",
    "- (NSString *)yu_fullscreentranslate_sourceMatchKey:",
    "- (void)yu_fullscreentranslate_parseTextResponse:",
    "- (NSString *)yu_fullscreentranslate_signatureQueryForText:",
    "- (BOOL)yu_fullscreentranslate_shouldRetryCanonicalSignatureForText:",
)


def _method_end(source: str, open_brace: int) -> int:
    """Return the index of a method's closing brace, ignoring literals/comments."""
    depth = 0
    in_line_comment = False
    in_block_comment = False
    in_string = False
    in_char = False
    escaped = False
    index = open_brace
    while index < len(source):
        character = source[index]
        following = source[index + 1] if index + 1 < len(source) else ""

        if in_line_comment:
            if character == "\n":
                in_line_comment = False
            index += 1
            continue
        if in_block_comment:
            if character == "*" and following == "/":
                in_block_comment = False
                index += 2
            else:
                index += 1
            continue
        if in_string:
            if escaped:
                escaped = False
            elif character == "\\":
                escaped = True
            elif character == '"':
                in_string = False
            index += 1
            continue
        if in_char:
            if escaped:
                escaped = False
            elif character == "\\":
                escaped = True
            elif character == "'":
                in_char = False
            index += 1
            continue

        if character == "/" and following == "/":
            in_line_comment = True
            index += 2
            continue
        if character == "/" and following == "*":
            in_block_comment = True
            index += 2
            continue
        if character == '"':
            in_string = True
            index += 1
            continue
        if character == "'":
            in_char = True
            index += 1
            continue
        if character == "{":
            depth += 1
        elif character == "}":
            depth -= 1
            if depth == 0:
                return index
        index += 1
    raise AssertionError("unterminated extracted Objective-C method")


def extract_method(source: str, signature: str) -> str:
    assert source.count(signature) == 1, f"expected one production method: {signature}"
    start = source.index(signature)
    open_brace = source.index("{", start)
    end = _method_end(source, open_brace)
    return source[start : end + 1]


def production_methods() -> str:
    source = SERVICE_PATH.read_text(encoding="utf-8")
    methods = [extract_method(source, signature) for signature in METHOD_SIGNATURES]
    translate, match_key, parse, signature_query, retry_predicate = methods

    # These assertions make the fixture fail closed if the production delta is
    # renamed or silently loses the safety behavior this regression test covers.
    required = (
        "if (index >= lines.count)",
        "candidate.length > 1900 || candidateData.length > 5800",
        "completion(lines, @\"单条OCR文字超过百度通用文本翻译单次请求限制",
        "if (errorMessage) {\n            completion(lines, errorMessage);",
        "pendingBySource",
        "matches.firstObject",
        "if (translated.length > 0)",
        "componentsSeparatedByCharactersInSet",
        "NSJSONSerialization JSONObjectWithData",
        "error_code",
        "trans_result",
    )
    combined = "\n".join(methods)
    for snippet in required:
        assert snippet in combined, f"production translation contract missing: {snippet}"
    assert "query.length <= 20" in signature_query
    assert "substringToIndex:10" in signature_query
    assert "query.length - 10" in signature_query
    assert "errorCode != 54001" in retry_predicate
    assert "query.length <= 20" in retry_predicate
    assert "yu_fullscreentranslate_signatureQueryForText" in retry_predicate
    assert "NSURLSession" not in combined
    assert "UIImage" not in combined
    assert "VNRecognize" not in combined
    return "\n\n".join(methods)


def generate(destination: pathlib.Path) -> pathlib.Path:
    scaffold = SCAFFOLD_PATH.read_text(encoding="utf-8")
    assert scaffold.count(MARKER) == 1
    output = scaffold.replace(MARKER, production_methods())
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_text(output, encoding="utf-8")
    return destination


def structural_checks() -> str:
    scaffold = SCAFFOLD_PATH.read_text(encoding="utf-8")
    service = SERVICE_PATH.read_text(encoding="utf-8")
    for signature in METHOD_SIGNATURES:
        assert service.count(signature) == 1, f"production method missing/duplicated: {signature}"
    assert scaffold.count(MARKER) == 1
    for case in (
        "YuFullScreenTranslateLine",
        "fixtureResponses",
        "sentQueries",
        "yu_fullscreentranslate_sendTextQuery",
        "TestTwoGroupsFirstSuccessSecondFailure",
        "TestFirstFailure",
        "TestOverlongAfterSuccess",
        "TestOverlongFirstDoesNotSend",
        "TestReversedAndDuplicateSources",
        "TestBlankAndUnmatchedResults",
        "TestParseInvalidJSONAndAPIErrors",
        "TestLongQuerySignatureCanonicalization",
        "TestCanonicalSignatureFallbackDecision",
        "1900",
        "1901",
        "translation batching/matching",
    ):
        assert case in scaffold, f"fixture coverage missing: {case}"
    for forbidden in ("<UIKit/UIKit.h>", "<Vision/Vision.h>", "NSURLSession", "_UICreateScreenUIImage"):
        assert forbidden not in scaffold, f"fixture must not use capture/network/OCR: {forbidden}"
    return production_methods()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run", action="store_true", help="on macOS, compile and execute the native fixture")
    parser.add_argument("--emit", type=pathlib.Path, help="also retain generated Objective-C fixture source")
    args = parser.parse_args()

    body = structural_checks()
    if args.emit:
        fixture = generate(args.emit.resolve())
        workdir = fixture.parent
        source_path = fixture
        tempdir = None
        print(f"Generated production-based native fixture: {fixture}")
    else:
        tempdir = tempfile.TemporaryDirectory(prefix="yu-fullscreen-translation-core-")
        workdir = pathlib.Path(tempdir.name)
        source_path = generate(workdir / "translation-core-fixture.m")

    print(f"PASS: extracted {len(body.splitlines())} production translation-core lines; structural checks passed")
    if not args.run:
        print("Native Foundation fixture not executed (use --run on macOS/Xcode).")
        if tempdir is not None:
            tempdir.cleanup()
        return 0
    if platform.system() != "Darwin":
        print("SKIP: --run requested, but native Foundation fixture requires macOS/Xcode; no mocked logic was run.")
        if tempdir is not None:
            tempdir.cleanup()
        return 0

    executable = workdir / "translation-core-fixture"
    command = [
        "xcrun",
        "clang",
        "-fobjc-arc",
        "-fblocks",
        "-Wall",
        "-Wextra",
        "-Werror",
        str(source_path),
        "-framework",
        "Foundation",
        "-o",
        str(executable),
    ]
    print("Compile:", shlex.join(command))
    subprocess.run(command, cwd=ROOT, check=True)
    subprocess.run([str(executable)], cwd=ROOT, check=True)
    if tempdir is not None:
        tempdir.cleanup()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
