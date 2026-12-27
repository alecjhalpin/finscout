#!/usr/bin/env python3
"""Renames exported xcresult attachments to the names the tests gave them."""
import json, pathlib, re, sys
out = pathlib.Path(sys.argv[1])
for test in json.loads((out / "manifest.json").read_text()):
    for a in test["attachments"]:
        src = out / a["exportedFileName"]
        name = re.sub(r"_\d+_[0-9A-F-]{36}", "", a["suggestedHumanReadableName"])
        if src.exists(): src.rename(out / name)
