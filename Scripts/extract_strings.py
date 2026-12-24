#!/usr/bin/env python3
"""List every user-facing string in the app sources, in String Catalog key form.

Xcode extracts strings itself on build. This script lets CI check translations without Xcode.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
NOT_TEXT = re.compile(
    r'(systemImage: |systemName: |verbatim: |accessibilityIdentifier\(|Color\(|named: |appendingPathComponent\(|'
    r'arguments\.contains\(|label: |withIdentifiers: \[|identifier: |as String: |separator: |case \.\w+: |\?\? |contains: |'
    r'#error\(|#Predicate|String\(format: |languageCode: |return |hasPrefix\(|\? |: )$')
LABEL_FILES = {"Labels.swift"}
NEVER_SHOWN = {"Development", "TradeMemory.connectivity", "TradeMemory.session", "US", "%lld %lld"}
# Looked up at run time from values, so no literal exists for the script to find.
DYNAMIC = ["Dishwasher", "Dryer", "Range", "Refrigerator", "Washer"]


def keys():
    found = {}
    for path in sorted((ROOT / "App").rglob("*.swift")):
        for line in path.read_text().splitlines():
            code = line.split("//")[0] if "http" not in line else line
            for match in re.finditer(r'"((?:[^"\\]|\\\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)|\\.)*)"', code):
                text, before = match.group(1), code[:match.start()]
                if not re.search(r"[A-Za-z]{2}", text):
                    continue
                is_symbol = path.name in LABEL_FILES and re.fullmatch(r"[a-z0-9.]+", text)
                shown_choice = re.search(r"(\? |: )$", before) and re.match(r"[A-Z]", text) and "systemImage:" not in before.rsplit("(", 1)[-1]
                if is_symbol or (NOT_TEXT.search(before) and not shown_choice):
                    continue
                key = re.sub(r"\\\(((?:[^()]|\((?:[^()]|\([^()]*\))*\))*)\)", placeholder, text)
                if key not in NEVER_SHOWN:
                    found.setdefault(key, path.name)
    for key in DYNAMIC:
        found.setdefault(key, "dynamic")
    return found


def placeholder(match):
    expression = match.group(1)
    is_text = expression in {"brand", "category", "used", "typed", "savedTitle"} or "title" in expression or "localized" in expression
    return "%@" if is_text else "%lld"


if __name__ == "__main__":
    for key, source in keys().items():
        print(f"{source}\t{key}" if "-v" in sys.argv else key)
