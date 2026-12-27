#!/usr/bin/env python3
"""Builds data/state-outlines.json from us-atlas (US Census cartographic boundaries, 1:10,000,000).
Usage: build_state_outlines.py path/to/states-10m.json"""
import json, pathlib, sys
POSTAL = {"01":"AL","02":"AK","04":"AZ","05":"AR","06":"CA","08":"CO","09":"CT","10":"DE","11":"DC","12":"FL","13":"GA","15":"HI","16":"ID","17":"IL","18":"IN","19":"IA","20":"KS","21":"KY","22":"LA","23":"ME","24":"MD","25":"MA","26":"MI","27":"MN","28":"MS","29":"MO","30":"MT","31":"NE","32":"NV","33":"NH","34":"NJ","35":"NM","36":"NY","37":"NC","38":"ND","39":"OH","40":"OK","41":"OR","42":"PA","44":"RI","45":"SC","46":"SD","47":"TN","48":"TX","49":"UT","50":"VT","51":"VA","53":"WA","54":"WV","55":"WI","56":"WY"}
t = json.loads(pathlib.Path(sys.argv[1]).read_text())
sx, sy = t["transform"]["scale"]; tx, ty = t["transform"]["translate"]
arcs = []
for a in t["arcs"]:
    x = y = 0; pts = []
    for dx, dy in a:
        x += dx; y += dy; pts.append((round(x * sx + tx, 4), round(y * sy + ty, 4)))
    arcs.append(pts)
def ring(ids):
    out = []
    for i in ids:
        p = arcs[i] if i >= 0 else arcs[~i][::-1]
        out += p[1:] if out else p
    return [c for pt in out for c in pt]
states = []
for g in t["objects"]["states"]["geometries"]:
    if g["id"] not in POSTAL: continue
    polys = [g["arcs"]] if g["type"] == "Polygon" else g["arcs"]
    states.append({"state": POSTAL[g["id"]], "name": g["properties"]["name"], "rings": [ring(r) for p in polys for r in p]})
states.sort(key=lambda s: s["state"])
assert len(states) == 51, len(states)
out = {"schemaVersion": 1, "source": "US Census Bureau cartographic boundary files, 1:10,000,000, via us-atlas 3", "licence": "Census data: public domain. us-atlas: ISC", "states": states}
pathlib.Path(__file__).resolve().parent.parent.joinpath("data/state-outlines.json").write_text(json.dumps(out, separators=(",", ":")))
