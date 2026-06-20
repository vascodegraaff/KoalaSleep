#!/usr/bin/env python3
"""Extract harness screenshots from an .xcresult bundle into a flat screens directory.

Usage: extract_screenshots.py <result.xcresult> <out_screens_dir>

Each XCTAttachment saved by KoalaFlowSnapshotTests is named after a manifest nodeKey
with "/" rewritten to "__" (e.g. screen__dashboard-populated). We run
`xcrun xcresulttool export attachments`, read its manifest.json, and copy each of our
named attachments to <out_dir>/<name>.png. Attachments that aren't ours (failure
auto-screenshots, etc.) are ignored.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

# xcresulttool appends "_<index>_<UUID>" to each attachment's human-readable name.
SUFFIX_RE = re.compile(r"_\d+_[0-9A-Fa-f]{8}-[0-9A-Fa-f-]{27}$")

# Our attachment names start with one of these manifest node-type prefixes.
PREFIXES = ("screen__", "sheet__", "cover__", "alert__", "anim__", "panel__", "state__", "component__")


def find_attachments(node, acc):
    """Recursively collect dicts that look like an exported attachment record."""
    if isinstance(node, dict):
        name = node.get("suggestedHumanReadableName") or node.get("name")
        exported = node.get("exportedFileName") or node.get("exportedFile")
        if name and exported:
            acc.append((name, exported))
        for v in node.values():
            find_attachments(v, acc)
    elif isinstance(node, list):
        for v in node:
            find_attachments(v, acc)


def main():
    if len(sys.argv) != 3:
        print("usage: extract_screenshots.py <result.xcresult> <out_dir>", file=sys.stderr)
        return 2
    xcresult, out_dir = sys.argv[1], sys.argv[2]
    if not os.path.exists(xcresult):
        print(f"no xcresult at {xcresult}", file=sys.stderr)
        return 1
    os.makedirs(out_dir, exist_ok=True)

    tmp = tempfile.mkdtemp(prefix="koala-shots-")
    try:
        subprocess.run(
            ["xcrun", "xcresulttool", "export", "attachments",
             "--path", xcresult, "--output-path", tmp],
            check=True, capture_output=True, text=True,
        )
        manifest_path = os.path.join(tmp, "manifest.json")
        if not os.path.exists(manifest_path):
            print(f"no manifest.json produced in {tmp}", file=sys.stderr)
            return 1
        manifest = json.load(open(manifest_path))

        pairs = []
        find_attachments(manifest, pairs)

        copied = 0
        seen = set()
        for name, exported in pairs:
            if not name.startswith(PREFIXES):
                continue
            base = name
            for ext in (".png", ".jpg", ".jpeg", ".heic"):
                if base.lower().endswith(ext):
                    base = base[: -len(ext)]
            base = SUFFIX_RE.sub("", base)
            dest = os.path.join(out_dir, base + ".png")
            src = os.path.join(tmp, exported)
            if not os.path.exists(src):
                continue
            shutil.copyfile(src, dest)
            seen.add(base)
            copied += 1

        print(f"extracted {copied} screenshot(s) ({len(seen)} unique node(s)) -> {out_dir}")
        if copied == 0:
            print("note: no matching attachments found. Manifest top-level keys:",
                  list(manifest.keys()) if isinstance(manifest, dict) else type(manifest).__name__,
                  file=sys.stderr)
        return 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
