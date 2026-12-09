"""Gives attachments exported by `xcresulttool export attachments` their readable names."""
import json
import os
import shutil
import sys

folder = sys.argv[1]
manifest_path = os.path.join(folder, "manifest.json")
if not os.path.exists(manifest_path):
    sys.exit(0)

with open(manifest_path) as handle:
    manifest = json.load(handle)


def attachments(node):
    if isinstance(node, dict):
        if "exportedFileName" in node:
            yield node
        for value in node.values():
            yield from attachments(value)
    elif isinstance(node, list):
        for value in node:
            yield from attachments(value)


for item in attachments(manifest):
    source = os.path.join(folder, item["exportedFileName"])
    readable = item.get("suggestedHumanReadableName") or item["exportedFileName"]
    extension = os.path.splitext(item["exportedFileName"])[1] or ".png"
    target = os.path.join(folder, readable.split("_")[0] + extension)
    if os.path.exists(source) and source != target:
        shutil.move(source, target)
