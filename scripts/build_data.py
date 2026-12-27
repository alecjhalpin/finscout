#!/usr/bin/env python3
"""Copies data/ into the app bundle folder and writes the hash manifest the app checks at launch.
Every file is compacted, so the hash covers exactly the bytes that ship. Run after any change in data/."""
import hashlib, json, pathlib, shutil
from us_spelling import convert_data
root = pathlib.Path(__file__).resolve().parent.parent
src, out = root / "data", root / "FinScout/Data"
if out.exists(): shutil.rmtree(out)
out.mkdir(parents=True)
files = []
for p in sorted(src.glob("*.json")):
    b = json.dumps(convert_data(json.loads(p.read_text())), separators=(",", ":"), ensure_ascii=False, sort_keys=True).encode()
    (out / p.name).write_bytes(b)
    files.append({"file": p.name, "sha256": hashlib.sha256(b).hexdigest(), "bytes": len(b)})
images = src / "species-images"
if images.exists():
    for p in sorted(images.glob("*.jpg")): shutil.copy(p, out / p.name)
scenery = src / "scenery"
if scenery.exists():
    for p in sorted(scenery.glob("scene-*.jpg")): shutil.copy(p, out / p.name)
    shutil.copy(scenery / "scenery.json", out / "scenery.json")
version = hashlib.sha256("".join(f["sha256"] for f in files).encode()).hexdigest()[:10]
(out / "data-manifest.json").write_text(json.dumps({"schemaVersion": 1, "version": version, "files": files}, indent=1))
print(f"{len(files)} files, version {version}")
