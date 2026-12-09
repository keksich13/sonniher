"""Fails when app text has no Russian translation.

Usage: check-localization.py <derived-data-dir> <Localizable.xcstrings> [<SoundNames.xcstrings>]

The Swift compiler writes every localizable string it sees (Text("..."), String(localized:), LocalizedStringKey
parameters) to *.stringsdata files when SWIFT_EMIT_LOC_STRINGS is on. Each of those keys must have a Russian
translation in the catalog, with the same format arguments as the key.
"""
import json
import pathlib
import re
import sys

SPECIFIER = re.compile(r"%(?:(\d+)\$)?(?:#@\w+@|[-+ #0]*\d*(?:\.\d+)?(?:hh|h|ll|l|q|z|t|j)?[@dDiuUxXoOfeEgGcCsSpaA])")


def specifiers(text):
    """The format arguments of a string, in argument order, e.g. ['@', 'lld']."""
    text = text.replace("%%", "")
    found = []
    position = 0
    for match in SPECIFIER.finditer(text):
        index = int(match.group(1)) if match.group(1) else position + 1
        position = index if not match.group(1) else position + 1
        kind = re.sub(r"^%(\d+\$)?[-+ #0]*\d*(\.\d+)?", "", match.group(0))
        found.append((index, kind))
    return [kind for _, kind in sorted(found)]


def values(localization):
    """Every string of one language of a catalog entry, with plural and device variations."""
    if "stringUnit" in localization:
        yield localization["stringUnit"]["value"]
    for variation in localization.get("variations", {}).values():
        for case in variation.values():
            yield from values(case)


def extracted_keys(derived_data):
    keys = {}
    for path in pathlib.Path(derived_data).rglob("*.stringsdata"):
        if "/Sonniher.build/Objects-normal/" not in str(path):
            continue  # only the app target, not the test bundles
        data = json.loads(path.read_text())
        for table, entries in data.get("tables", {}).items():
            for entry in entries:
                keys.setdefault((table, entry["key"]), set()).add(pathlib.Path(data.get("source", "?")).name)
    return keys


def main():
    derived_data, catalog_path = sys.argv[1], sys.argv[2]
    catalog = json.loads(pathlib.Path(catalog_path).read_text())["strings"]
    problems = []

    for key, entry in sorted(catalog.items()):
        ru = entry.get("localizations", {}).get("ru")
        if ru is None:
            problems.append(f"no Russian translation in the catalog: {key!r}")
            continue
        expected = specifiers(key)
        for value in values(ru):
            if specifiers(value) != expected:
                problems.append(f"Russian arguments {specifiers(value)} don't match {expected} in {key!r}: {value!r}")
        for value in values(entry.get("localizations", {}).get("en", {})):
            if specifiers(value) != expected:
                problems.append(f"English arguments {specifiers(value)} don't match {expected} in {key!r}: {value!r}")

    keys = extracted_keys(derived_data)
    if not keys:
        problems.append(f"no .stringsdata files found under {derived_data}; is SWIFT_EMIT_LOC_STRINGS on?")
    used = set()
    for (table, key), sources in sorted(keys.items()):
        if table != "Localizable":
            continue
        used.add(key)
        if not re.search(r"[A-Za-z]", re.sub(SPECIFIER, "", key)):
            continue  # only numbers or punctuation, nothing to translate
        if key not in catalog:
            problems.append(f"missing from the catalog: {key!r} (used in {', '.join(sorted(sources))})")

    unused = sorted(set(catalog) - used)
    print(f"{len(used)} localizable strings in the code, {len(catalog)} in the catalog.")
    if unused:
        print("In the catalog but not found in the code (fine if they're looked up dynamically):")
        for key in unused:
            print(f"  {key!r}")

    if len(sys.argv) > 3:
        sounds = json.loads(pathlib.Path(sys.argv[3]).read_text())["strings"]
        for key, entry in sorted(sounds.items()):
            for language in ("en", "ru"):
                if language not in entry.get("localizations", {}):
                    problems.append(f"sound name {key!r} has no {language} name")
        print(f"{len(sounds)} sound names.")

    if problems:
        print(f"\n{len(problems)} localization problem(s):")
        for problem in problems:
            print(f"  - {problem}")
        sys.exit(1)
    print("Every string has a Russian translation.")


if __name__ == "__main__":
    main()
