#!/usr/bin/env python3
import argparse
import json
import sys
import unicodedata
from pathlib import Path
from typing import Any, Iterator


def iter_strings(value: Any, path: str = "$") -> Iterator[tuple[str, str]]:
    if isinstance(value, str):
        yield path, value
    elif isinstance(value, list):
        for index, item in enumerate(value):
            yield from iter_strings(item, f"{path}[{index}]")
    elif isinstance(value, dict):
        for key, item in value.items():
            yield from iter_strings(item, f"{path}.{key}")


def classify(character: str) -> str | None:
    codepoint = ord(character)
    if 0xE0000 <= codepoint <= 0xE007F:
        return "TAG character (invisible; review for ASCII smuggling)"
    if codepoint in {0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF}:
        return "zero-width character"
    if 0x202A <= codepoint <= 0x202E or 0x2066 <= codepoint <= 0x2069:
        return "bidirectional control"
    if unicodedata.category(character) == "Cc" and character not in "\n\r\t":
        return "control character"
    return None


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Find invisible Unicode controls associated with prompt smuggling."
    )
    parser.add_argument("file", type=Path, help="JSON request payload to inspect")
    args = parser.parse_args()

    with args.file.open(encoding="utf-8") as payload_file:
        payload = json.load(payload_file)

    findings = 0
    regional_indicators = 0
    for json_path, text in iter_strings(payload):
        for index, character in enumerate(text):
            codepoint = ord(character)
            if 0x1F1E6 <= codepoint <= 0x1F1FF:
                regional_indicators += 1
            classification = classify(character)
            if classification is None:
                continue
            findings += 1
            name = unicodedata.name(character, "UNNAMED")
            print(
                f"REVIEW {json_path}[{index}]: U+{codepoint:04X} {name} - {classification}"
            )

    print(f"File: {args.file}")
    print(f"Suspicious invisible/control characters: {findings}")
    print(f"Regional-indicator characters (visible flag components): {regional_indicators}")
    if regional_indicators:
        print("INFO: regional indicators are not ASCII smuggling by themselves; retain context for triage.")
    return 2 if findings else 0


if __name__ == "__main__":
    sys.exit(main())