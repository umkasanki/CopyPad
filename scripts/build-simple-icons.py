#!/usr/bin/env python3
"""Builds Sources/CopyPad/Resources/simple-icons.json from a Simple Icons
npm package (https://www.npmjs.com/package/simple-icons).

    npm pack simple-icons && tar xzf simple-icons-*.tgz
    python3 -I scripts/build-simple-icons.py package Sources/CopyPad/Resources/simple-icons.json

Output: {"version": "...", "icons": [[slug, title, hex, path, [aliases]], ...]}
sorted by title. Icons without a single path or a valid colour are skipped.
"""
import json
import os
import re
import sys

package, output = sys.argv[1], sys.argv[2]
with open(os.path.join(package, "data", "simple-icons.json")) as f:
    meta = json.load(f)
with open(os.path.join(package, "package.json")) as f:
    version = json.load(f)["version"]

path_pattern = re.compile(r'<path d="([^"]+)"')
icons, skipped = [], []
for icon in meta:
    slug = icon["slug"]
    try:
        with open(os.path.join(package, "icons", slug + ".svg")) as f:
            svg = f.read()
    except OSError:
        skipped.append(slug)
        continue
    match = path_pattern.search(svg)
    if not match or not re.fullmatch(r"[0-9A-Fa-f]{6}", icon["hex"]):
        skipped.append(slug)
        continue
    aliases = icon.get("aliases", {}).get("aka", [])
    icons.append([slug, icon["title"], icon["hex"].upper(), match.group(1), aliases])

icons.sort(key=lambda i: i[1].lower())
with open(output, "w") as f:
    json.dump({"version": version, "icons": icons}, f, ensure_ascii=False, separators=(",", ":"))
print(f"{len(icons)} icons, skipped: {skipped or 'none'}")
