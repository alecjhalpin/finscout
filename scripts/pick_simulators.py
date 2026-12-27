#!/usr/bin/env python3
"""Prints "udid|name" for one small and one large available iPhone on the newest runtime."""
import json, re, subprocess
data = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
ios = [(tuple(map(int, re.findall(r"\d+", k.split("iOS")[-1]))), v) for k, v in data.items() if ".iOS-" in k and v]
phones = [d for d in max(ios, key=lambda x: x[0])[1] if d["name"].startswith("iPhone")]
def pick(tests):
    for t in tests:
        for d in phones:
            if re.search(t, d["name"]): return d
picked = [pick([r"SE", r"\de$", r"^iPhone \d+$"]), pick([r"Pro Max", r"Plus", r"Pro"])]
seen = set()
for d in picked or phones[:1]:
    if d and d["udid"] not in seen:
        seen.add(d["udid"]); print(f'{d["udid"]}|{d["name"]}')
