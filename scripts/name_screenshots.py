#!/usr/bin/env python3
"""Keeps only the pictures the demo tests took on purpose, named as the tests named them.

Everything else is deleted from the export, because Xcode adds its own captures when a test fails, and one
from the live access test could show Georgia DNR data, which must never be published from here.
"""
import json, pathlib, re, sys
out = pathlib.Path(sys.argv[1])
keep = {}
skipped = 0
for test in json.loads((out / "manifest.json").read_text()):
    for a in test["attachments"]:
        name = re.sub(r"_\d+_[0-9A-F-]{36}", "", a["suggestedHumanReadableName"])
        demo = "testRealApp" not in test.get("testIdentifier", "testRealApp")
        if demo and re.fullmatch(r"(light|dark|large|flow|state)-[A-Za-z0-9-]*\.(png|jpe?g|heic)", name):
            keep[a["exportedFileName"]] = name
        else:
            skipped += 1
for f in list(out.iterdir()):
    if f.name in keep: f.rename(out / keep[f.name])
    else: f.unlink()
print(f"{len(keep)} demo pictures kept, {skipped} other attachments left out")
