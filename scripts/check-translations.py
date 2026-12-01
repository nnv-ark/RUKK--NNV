#!/usr/bin/env python3
"""Fail when a UI string has no English translation in App/Localizable.xcstrings.

The source of truth for "which strings the UI uses" is the compiler: with
SWIFT_EMIT_LOC_STRINGS=YES every LocalizedStringKey (Text, Label, Button,
.help, …) is written to a .stringsdata file next to the object files. This
script reads those files from a finished app build and checks each key
against the String Catalog.

A key fails when it is used by the UI and is either missing from the catalog
or has no translated, non-empty `en` value. Keys with no letters ("%lld",
"50%") are ignored: there is nothing to translate.

Known gaps live in scripts/untranslated-baseline.json. The list may only
shrink: a baseline key that is now translated (or no longer used) fails too,
so the fix is recorded by removing it from the list.

Usage:
  xcodebuild ... -derivedDataPath build/dd build CODE_SIGNING_ALLOWED=NO
  scripts/check-translations.py build/dd
  scripts/check-translations.py build/dd --write-baseline   # after translating
"""

import argparse
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "App", "Localizable.xcstrings")
BASELINE = os.path.join(ROOT, "scripts", "untranslated-baseline.json")
FORMAT_SPECIFIER = re.compile(r"%(\d+\$)?(lld|ld|d|@|f|\.\d+f|%)")


def has_words(key: str) -> bool:
    return any(ch.isalpha() for ch in FORMAT_SPECIFIER.sub("", key))


def used_keys(derived_data: str) -> dict[str, str]:
    """Localizable keys from this repo's sources -> first 'File.swift:line'."""
    files = glob.glob(os.path.join(derived_data, "**", "*.stringsdata"), recursive=True)
    if not files:
        sys.exit(f"No .stringsdata files under {derived_data}. Build the app target first.")
    keys: dict[str, str] = {}
    for path in files:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        source = data.get("source", "")
        # Only this repo's code; packages (FyrirtaekiKit, XMLCoder) have their own tables.
        if not source.startswith(ROOT + os.sep) or not os.path.exists(source):
            continue
        for entry in data.get("tables", {}).get("Localizable", []):
            key = entry["key"]
            if has_words(key):
                where = f"{os.path.relpath(source, ROOT)}:{entry['location']['startingLine']}"
                keys.setdefault(key, where)
    return keys


def is_translated(entry: dict) -> bool:
    en = entry.get("localizations", {}).get("en")
    if not en:
        return False
    if "stringUnit" in en:
        unit = en["stringUnit"]
        return unit.get("state") == "translated" and bool(unit.get("value", "").strip())
    return "variations" in en  # plural/device variations: trust their presence


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("derived_data", help="xcodebuild -derivedDataPath of a finished app build")
    parser.add_argument("--write-baseline", action="store_true",
                        help="rewrite the baseline to the current gaps")
    args = parser.parse_args()

    with open(CATALOG, encoding="utf-8") as f:
        catalog = json.load(f)["strings"]
    used = used_keys(args.derived_data)

    missing = {k: where for k, where in used.items()
               if catalog.get(k, {}).get("shouldTranslate", True)
               and not (k in catalog and is_translated(catalog[k]))}

    if args.write_baseline:
        with open(BASELINE, "w", encoding="utf-8") as f:
            json.dump(sorted(missing), f, ensure_ascii=False, indent=2)
            f.write("\n")
        print(f"Wrote {len(missing)} keys to {os.path.relpath(BASELINE, ROOT)}")
        return 0

    with open(BASELINE, encoding="utf-8") as f:
        baseline = set(json.load(f))

    new = sorted(k for k in missing if k not in baseline)
    fixed = sorted(k for k in baseline if k not in missing)

    for key in new:
        print(f"::error file={missing[key].rsplit(':', 1)[0]},line={missing[key].rsplit(':', 1)[1]}"
              f"::No English translation for {json.dumps(key, ensure_ascii=False)}"
              f" — add it to App/Localizable.xcstrings")
    for key in fixed:
        print(f"::error file=scripts/untranslated-baseline.json"
              f"::{json.dumps(key, ensure_ascii=False)} is translated or unused now"
              f" — remove it from the baseline (or run with --write-baseline)")

    print(f"{len(used)} UI strings, {len(missing)} without English "
          f"({len(baseline)} in baseline), {len(new)} new, {len(fixed)} to drop from baseline")
    return 1 if new or fixed else 0


if __name__ == "__main__":
    sys.exit(main())
