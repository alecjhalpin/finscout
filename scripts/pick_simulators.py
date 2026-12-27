#!/usr/bin/env python3
"""Prints "udid|name" for one small and one large available iPhone on the newest runtime."""
import json, re, subprocess, sys
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
ios = [(tuple(map(int, re.findall(r"\d+", k.split("iOS")[-1]))), v) for k, v in data.items() if ".iOS-" in k and v]
phones = [d for _, v in sorted(ios, key=lambda x: x[0], reverse=True) for d in v if d["name"].startswith("iPhone")]
def pick(tests):
    """The newest runtime that has a match wins; not every runtime has every model."""
    for t in tests:
        for d in phones:
            if re.search(t, d["name"]): return d
picked = [d for d in (pick([r"SE", r"\de$", r"^iPhone \d+$"]), pick([r"Pro Max", r"Plus", r"Pro"])) if d] or phones[:1]
if not picked: sys.exit(f"no iPhone simulator found: {data}")
seen = set()
for d in picked:
    if d["udid"] not in seen:
        seen.add(d["udid"]); print(f'{d["udid"]}|{d["name"]}')
