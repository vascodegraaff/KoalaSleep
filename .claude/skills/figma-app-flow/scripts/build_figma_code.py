#!/usr/bin/env python3
"""Produce the final use_figma `code` string for the app-flow board.

Reads flow-manifest.json + figma_build.js, narrows the manifest's nodes to those that
actually have a captured PNG in screensDir, injects the narrowed manifest in place of
the `/*__MANIFEST__*/ null` placeholder, and writes the result to <out> (default
/tmp/koala_figma_build.js). Prints a summary (node count, any nodes missing a PNG).

Usage: build_figma_code.py [out_path]
"""
import json
import os
import sys

SKILL_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(SKILL_DIR)))  # project root
MANIFEST = os.path.join(SKILL_DIR, "flow-manifest.json")
BUILDER = os.path.join(SKILL_DIR, "scripts", "figma_build.js")


def node_file(screens_dir, node_key):
    return os.path.join(screens_dir, node_key.replace("/", "__") + ".png")


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/koala_figma_build.js"
    m = json.load(open(MANIFEST))
    screens_dir = os.path.join(ROOT, m["screensDir"])

    have, missing = {}, []
    for key, node in m["nodes"].items():
        if os.path.exists(node_file(screens_dir, key)):
            have[key] = node
        else:
            missing.append(key)

    m["nodes"] = have
    builder = open(BUILDER).read()
    if "/*__MANIFEST__*/ null" not in builder:
        print("ERROR: placeholder not found in figma_build.js", file=sys.stderr)
        return 1
    code = builder.replace("/*__MANIFEST__*/ null", json.dumps(m))
    with open(out, "w") as f:
        f.write(code)

    print(f"wrote {out}")
    print(f"nodes with screenshots: {len(have)}")
    if missing:
        print(f"nodes WITHOUT a screenshot (skipped): {', '.join(missing)}")
    print(f"code length: {len(code)} chars")
    return 0


if __name__ == "__main__":
    sys.exit(main())
