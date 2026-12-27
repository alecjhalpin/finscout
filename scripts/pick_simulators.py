#!/usr/bin/env python3
"""Prints "udid|name" for a small or a large available iPhone. Usage: pick_simulators.py small|large"""
import json, re, subprocess, sys
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
ios = [(tuple(map(int, re.findall(r"\d+", k.split("iOS")[-1]))), v) for k, v in data.items() if ".iOS-" in k and v]
phones = [d for _, v in sorted(ios, key=lambda x: x[0], reverse=True) for d in v if d["name"].startswith("iPhone")]
def pick(tests):
    """The newest runtime that has a match wins; not every runtime has every model."""
    for t in tests:
        for d in phones:
            if re.search(t, d["name"]): return d
want = {"small": [r"SE", r"\de$", r"^iPhone \d+$"], "large": [r"Pro Max", r"Plus", r"Pro"]}[sys.argv[1] if len(sys.argv) > 1 else "large"]
d = pick(want) or (phones[0] if phones else sys.exit("no iPhone simulator found"))
print(f'{d["udid"]}|{d["name"]}')
