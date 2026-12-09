"""Sorts the attachments that `xcresulttool export attachments` wrote into a folder.

Named screenshots ("en-01-tonight_0_<uuid>.png") become en-01-tonight.png in the folder itself.
Everything else XCTest attached, such as the screen and element tree of a failing test, moves to
diagnostics/<test>/ under a file name that is safe everywhere. Screen recordings are deleted: they
are far too big to keep.
"""
import json
import os
import re
import shutil
import sys

SCREENSHOT = re.compile(r"^(en|ru)-\d\d-[a-z0-9-]+")


def attachments(node, test=None):
    """Yields (test identifier, attachment) pairs from the manifest, whatever its nesting."""
    if isinstance(node, dict):
        test = node.get("testIdentifier", test)
        if "exportedFileName" in node:
            yield test, node
        for value in node.values():
            yield from attachments(value, test)
    elif isinstance(node, list):
        for value in node:
            yield from attachments(value, test)


def safe(text):
    return re.sub(r"[^A-Za-z0-9.-]+", "-", text).strip("-.") or "attachment"


folder = sys.argv[1]
manifest_path = os.path.join(folder, "manifest.json")
if not os.path.exists(manifest_path):
    sys.exit(0)

with open(manifest_path) as handle:
    manifest = json.load(handle)

counts = {}
for test, item in attachments(manifest):
    source = os.path.join(folder, item["exportedFileName"])
    if not os.path.exists(source):
        continue
    readable = item.get("suggestedHumanReadableName") or item["exportedFileName"]
    extension = os.path.splitext(item["exportedFileName"])[1].lower() or ".png"

    screenshot = SCREENSHOT.match(readable)
    if screenshot:
        shutil.move(source, os.path.join(folder, screenshot.group(0) + extension))
        continue
    if extension in (".mp4", ".mov"):
        os.remove(source)
        continue

    test_name = safe((test or "unknown").replace("()", ""))
    counts[test_name] = counts.get(test_name, 0) + 1
    name = readable.split("_")[0]
    if name.lower().endswith(extension):
        name = name[: -len(extension)]
    target = os.path.join(folder, "diagnostics", test_name)
    os.makedirs(target, exist_ok=True)
    shutil.move(source, os.path.join(target, f"{counts[test_name]:02d}-{safe(name)}{extension}"))
