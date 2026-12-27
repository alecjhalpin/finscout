#!/usr/bin/env python3
"""Imports a fish catalogue folder (species.json and images/) and shrinks the photos for the app. Usage: import_species.py <folder>"""
import json, pathlib, shutil, sys
from PIL import Image
src, out = pathlib.Path(sys.argv[1]), pathlib.Path("data/species-images")
allowed = {"CC0-1.0", "CC-BY-4.0", "CC-BY-2.0", "CC-BY-SA-2.0", "Public domain"}
pack = json.loads((src / "species.json").read_text())
images = [i for t in pack["taxa"] for i in t["images"]]
bad = {i["licence"] for i in images} - allowed
if bad: sys.exit(f"licences not cleared for the public repository: {bad}")
wanted = {pathlib.Path(i["file"]).name for i in images}
out.mkdir(exist_ok=True)
for f in out.iterdir():
    if f.name not in wanted: f.unlink()
for i in images:
    f = out / pathlib.Path(i["file"]).name
    if f.exists(): continue
    im = Image.open(src / i["file"]).convert("RGB")
    im.thumbnail((900, 900) if i.get("isPrimary") else (700, 700), Image.LANCZOS)
    im.save(f, quality=76, optimize=True, progressive=True)
    print("added", f.name)
shutil.copy(src / "species.json", "data/species.json")
print(len(pack["taxa"]), "fish,", len(images), "pictures")
