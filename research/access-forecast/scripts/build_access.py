#!/usr/bin/env python3
"""Build access-us-ga.json from official layers.

  build_access.py --inspect           save each source's metadata and 3 raw rows, then stop
  build_access.py                     fetch, normalise, merge, validate, write

Rules: missing facts stay "unknown"; "public" needs quoted evidence in sources.json; "verified" also needs
the managing agency's own data; "open" needs a reviewed closures page AND an explicit open status in the source.
"""
import argparse, copy, datetime as dt, difflib, html, json, math, os, re, sys, time, urllib.parse
from common import fetch, fetch_json, now, sha, write_json

HERE = os.path.dirname(os.path.abspath(__file__))
BBOX = (30.3, 35.002, -85.7, -80.7)                     # lat min/max, lon min/max. The north edge is tight: the DNR layer has North Carolina rows
REFRESH_DAYS = 30
YES, NO = {"yes", "y", "true", "1"}, {"no", "n", "false", "0", "none"}
KINDS = [("boatRamp", r"\bramp|boat(ing)? (launch|access)"), ("pier", r"\bpier\b"), ("dock", r"\bdock\b"),
         ("carryInLaunch", r"kayak|canoe|carry|paddl|hand launch"), ("bank", r"\bbank\b|shore(line)? fishing|fishing site"),
         ("other", r"boating site")]                    # "boating site" alone does not say ramp or carry-in
RESTRICTED = r"private property|restrict|member|campers|guests"  # wording that limits who may use a place
EXCLUDE = r"\bmarina\b"                                 # commercial businesses, not public entry points

def tri(v, bad=None):
    if v is None or str(v).strip() == "": return "unknown"
    s = str(v).strip().lower()
    if s in YES: return "yes"
    if s in NO: return "no"
    if s in {"u", "tbd", "unknown"}: return "unknown"
    if bad is not None: bad[str(v)] = bad.get(str(v), 0) + 1
    return "unknown"

def text(v):
    v = re.sub(r"\s+", " ", str(v)).strip() if v is not None else ""
    return v or None

def kinds_of(s):
    ks = [k for k, rx in KINDS if re.search(rx, s, re.I)]
    return [k for k in ks if k != "other"] or ks

def holds(a, cond):
    """cond: {field: regex}. A field prefixed with ! must NOT match. All must hold."""
    return all(bool(re.search(rx, str(a.get(k.lstrip("!")) or ""), re.I)) != k.startswith("!") for k, rx in cond.items())

def official(url, hosts):
    """Only a listed agency host over https counts as an official link; the DNR layer also links to blogs and shops."""
    h = urllib.parse.urlparse(url or "")
    return h.scheme == "https" and bool(re.search(hosts, h.hostname or "")) if hosts else (url or "").startswith("https://")

def layer_url(cfg):
    if cfg["type"] == "arcgisLayer": return cfg["url"], None
    item, _ = fetch_json(f"https://www.arcgis.com/sharing/rest/content/items/{cfg['itemID']}?f=json")
    url = item["url"].rstrip("/")
    if not re.search(r"/\d+$", url):
        svc, _ = fetch_json(url + "?f=json")
        pts = [l for l in svc["layers"] if l.get("geometryType", "esriGeometryPoint") == "esriGeometryPoint"]
        if len(pts) != 1: raise RuntimeError(f"{url} has {len(pts)} point layers; put the right one in sources.json")
        url += f"/{pts[0]['id']}"
    return url, item

def fetch_layer(url, where="1=1"):
    meta, _ = fetch_json(url + "?f=json")
    oid = next((f["name"] for f in meta["fields"] if f["type"] == "esriFieldTypeOID"), "OBJECTID")
    feats, page = [], min(meta.get("maxRecordCount", 1000), 1000)
    box = f"{BBOX[2]},{BBOX[0]},{BBOX[3]},{BBOX[1]}"
    base = {"where": where, "outFields": "*", "outSR": "4326", "f": "json", "geometry": box, "geometryType": "esriGeometryEnvelope",
            "inSR": "4326", "spatialRel": "esriSpatialRelIntersects", "orderByFields": oid}
    count, _ = fetch_json(url + "/query?" + urllib.parse.urlencode({**base, "returnCountOnly": "true", "orderByFields": ""}))
    h = b""
    while True:
        d, raw = fetch_json(url + "/query?" + urllib.parse.urlencode({**base, "resultOffset": len(feats), "resultRecordCount": page}))
        h += raw; feats += d["features"]
        if not d["features"] or len(feats) >= count["count"]: break
        time.sleep(1)
    if len(feats) != count["count"]: raise RuntimeError(f"{url}: got {len(feats)} of {count['count']} rows")
    return meta, feats, sha(h)

def first(a, names):
    for n in ([names] if isinstance(names, str) else names or []):
        if text(a.get(n)): return text(a[n])

def normalise(key, cfg, meta, feats, checked, report):
    f, out = cfg["fields"], []
    names = {x["name"] for x in meta["fields"]}
    missing = [n for v in f.values() if v for n in ([v] if isinstance(v, str) else v) if n not in names]
    if missing: raise RuntimeError(f"{key}: layer no longer has fields {missing}; review the mapping")
    gid = next((x["name"] for x in meta["fields"] if x["type"] == "esriFieldTypeGlobalID"), None)
    oid = next((x["name"] for x in meta["fields"] if x["type"] == "esriFieldTypeOID"), None)
    idf = f.get("id") or gid or oid
    if idf == oid: report["warnings"].append(f"{key}: only row numbers are available as IDs; they can change when the layer is rebuilt")
    drop = report["dropped"].setdefault(key, {}); bad = report["unmappedValues"].setdefault(key, {})
    def skip(why): drop[why] = drop.get(why, 0) + 1
    for ft in feats:
        a, g = ft["attributes"], ft.get("geometry") or {}
        lat, lon = g.get("y"), g.get("x")
        if not isinstance(lat, (int, float)) or not isinstance(lon, (int, float)) or lat != lat or lon != lon: skip("no geometry"); continue
        if not (BBOX[0] <= lat <= BBOX[1] and BBOX[2] <= lon <= BBOX[3]): skip("outside Georgia bounds"); continue
        if cfg.get("stateField") and not re.search(cfg["stateMatch"], str(a.get(cfg["stateField"]) or "")): skip("not Georgia"); continue
        why = next((d["why"] for d in cfg.get("dropIf", []) if holds(a, d["if"])), None)
        if why: skip(why); continue
        name, ktext = first(a, f["name"]), " ".join(str(a.get(n) or "") for n in f["kindText"])
        if cfg.get("kindFlags"): ks = list(dict.fromkeys(k for n, k in cfg["kindFlags"].items() if tri(a.get(n)) == "yes"))
        elif cfg.get("defaultKind"): ks = ["carryInLaunch"] if re.search("canoe|kayak", ktext, re.I) else [cfg["defaultKind"]]
        else: ks = kinds_of(ktext + " " + (name or ""))
        if not name: skip("no name"); continue
        if re.search(EXCLUDE, ktext, re.I) and not ks: skip("marina (business)"); continue
        if not ks: skip("no fishing or boating access type"); continue
        get = lambda k: first(a, f.get(k))
        acc_text = (get("accessText") or "").lower()
        access = "restricted" if re.search(RESTRICTED, acc_text) else "public" if cfg["publicEvidence"] else "unknown"
        if access == "public" and "publicIf" in cfg and not any(holds(a, c) for c in cfg["publicIf"]): access = "unknown"
        op = (get("operationText") or "").lower()
        operation = "closed" if "clos" in op else "seasonal" if "season" in op else "open" if op == "open" and holds(a, cfg.get("openIf", {"!": ""})) else "unknown"
        if operation in ("open", "unknown") and cfg.get("seasonalIf") and holds(a, cfg["seasonalIf"]): operation = "seasonal"
        fee = tri(a.get(f["fee"]), bad) if f.get("fee") else "unknown"
        am = {k: tri(a.get(f[k]), bad) if f.get(k) and k not in cfg.get("valueMap", {}) else "unknown" for k in ("parking", "restrooms", "wheelchairAccessible", "lighting", "fishCleaning")}
        for k, maps in cfg.get("valueMap", {}).items():     # agency wording -> yes/no
            am[k] = next((v for rx, v in maps if re.search(rx, str(a.get(f[k]) or ""), re.I)), "unknown")
        url = get("officialURL")
        permit = next((c for c in cfg.get("permitIf", []) if holds(a, c["if"])), {})
        cls = next((c["classes"] for c in cfg.get("waterClassIf", []) if holds(a, c["if"])), None)
        note = " ".join(x for x in [text(a.get(n["field"])) and n["prefix"] + text(a[n["field"]]) + n.get("suffix", "") for n in cfg.get("notes", [])
                                    if re.search(n.get("match", "."), str(a.get(n["field"]) or ""), re.I) and not re.search(n.get("skip", "^$"), str(a.get(n["field"]) or ""), re.I)] if x) or None
        p = {"id": None, "sourceID": key, "sourceFeatureID": str(a[idf]), "mergedFrom": [], "name": name, "kinds": ks,
             "waterClasses": cls if cls is not None else [w for w in ("freshwater", "saltwater", "tidal") if w in (get("waterClassText") or "").lower()],
             "waterbodyName": get("waterbodyName"), "waterbodyID": None,
             "latitude": round(lat, 6), "longitude": round(lon, 6), "coordinateQuality": cfg.get("coordinateQuality", "approximate"),
             "access": access, "operation": operation, "managingAgency": cfg.get("agencyNames", {}).get(get("managingAgency"), get("managingAgency")) or (cfg["authority"] if key == "usfs" else None),
             "county": get("county"), "state": "GA", "amenities": am, "fee": fee, "feeDescription": get("feeDescription"),
             "permitRequired": permit.get("required", "unknown"), "permitDescription": permit.get("description") or get("permitDescription"), "hours": get("hours"), "targetTaxonIDs": sorted({t for n, t in cfg.get("taxonFlags", {}).items() if tri(a.get(n)) == "yes"}),
             "officialURL": url if url and official(url, cfg.get("officialHosts")) else cfg["officialURL"], "lastCheckedAt": checked,
             "refreshBy": (dt.date.fromisoformat(checked[:10]) + dt.timedelta(days=REFRESH_DAYS)).isoformat(),
             "verification": "verified" if cfg["managingAgencyData"] and access == "public" else "pendingReview", "notes": note}
        for o in cfg.get("factsIf", []):                    # facts the managing agency states on its own page
            if holds(a, o["if"]): p.update(o["set"])
        out.append(p)
    report["kept"][key] = len(out)
    return out

def metres(p, q):
    a, b = math.radians(p["latitude"]), math.radians(q["latitude"])
    dx = math.radians(q["longitude"] - p["longitude"]) * math.cos((a + b) / 2)
    return 6371000 * math.hypot(b - a, dx)

def simple(n):
    return " ".join(re.sub(r"\b(boat|ramp|public|launch|landing|the|access|site|area|fishing|pier|dock)\b|[^a-z0-9 ]", " ", n.lower()).split())

def merge(points, report):
    """Join the same place from DIFFERENT sources: sharing a type, within 25 m, or within 75 m with a similar name. Near misses go to the report."""
    out = []
    for p in points:                                    # already in priority order
        hit = None
        for q in out:
            d = metres(p, q)
            if d > 250: continue
            sim = difflib.SequenceMatcher(None, simple(p["name"]), simple(q["name"])).ratio()
            if (d <= 25 or d <= 75 and sim >= 0.6) and p["sourceID"] != q["sourceID"] and set(p["kinds"]) & set(q["kinds"]): hit = q; break
            if d <= 75 or sim >= 0.8:
                report["possibleDuplicates"].append([q["sourceID"] + ":" + q["sourceFeatureID"], p["sourceID"] + ":" + p["sourceFeatureID"], round(d), round(sim, 2)])
        if not hit: out.append(p); continue
        hit["mergedFrom"].append({"sourceID": p["sourceID"], "sourceFeatureID": p["sourceFeatureID"]})
        for k in ("waterbodyName", "county", "managingAgency"):     # fill blanks only; never status, hours or fees from a weaker source
            hit[k] = hit[k] or p[k]
        if p["operation"] == "closed": hit["operation"] = "closed"  # a closure or restriction from any source wins
        if p["verification"] == "verified" and hit["verification"] != "verified" and hit["access"] == "unknown":   # the managing agency's own record settles access
            hit["access"], hit["verification"], hit["officialURL"] = "public", "verified", p["officialURL"]
        if p["access"] == "restricted" and hit["access"] != "restricted": hit["access"], hit["verification"] = "unknown", "pendingReview"
    return out

def assign_ids(points, registry):
    """IDs never change once given: the registry maps every source feature to its FinScout ID."""
    used = set(registry.values()); out = []
    for p in points:
        keys = [f"{p['sourceID']}:{p['sourceFeatureID']}"] + [f"{m['sourceID']}:{m['sourceFeatureID']}" for m in p["mergedFrom"]]
        known = [registry[k] for k in ["also:" + keys[0]] + keys if k in registry and registry[k] not in out]
        if known: p["id"] = known[0]
        else:
            slug = re.sub(r"[^a-z0-9]+", "-", p["name"].lower()).strip("-")[:48]
            base = i = f"us-ga-access-{slug}"; n = 2
            while i in used: i = f"{base}-{n}"; n += 1
            p["id"] = i
            if keys[0] in registry: registry["also:" + keys[0]] = i    # shares a merged record in the full file but stands alone in the public one
        used.add(p["id"]); out.append(p["id"])
        for k in keys: registry.setdefault(k, p["id"])

def apply_closures(points, cl, page_hash, report):
    current = bool(cl["reviewedPageHash"]) and cl["reviewedPageHash"] == page_hash
    if not current: report["warnings"].append(f"closures page not reviewed at its current version ({page_hash}); no point will be shown as open")
    for it in cl["items"]:
        n = 0
        for p in points:
            hay = f"{p['name']} {p['waterbodyName'] or ''}"
            if re.search(it["match"], hay, re.I) and (not it["county"] or not p["county"] or it["county"].lower() in p["county"].lower()):
                p["operation"], p["notes"] = it["operation"], " ".join(x for x in (p["notes"], f"{it['note']} Source: {cl['url']}") if x); n += 1
        report["closureMatches"][it["match"]] = n
    if not current:
        for p in points:
            if p["operation"] == "open": p["operation"] = "unknown"

def notices(page):
    """The visible notices only, so menus and press releases on the same page do not trigger a review. None if the page has lost its layout."""
    t = " ".join(html.unescape(re.sub(r"(?s)<(script|style).*?</\1>|<[^>]+>", " ", page.decode("utf-8", "replace"))).split())
    m = re.search(r"Alerts & Closures Last Updated.*?What License Do I Need", t)
    return m.group(0) if m else None

def closure_hash(page):
    t = notices(page)
    return sha(t.encode()) if t else "unavailable: page layout changed"

def validate(points):
    errs, ids = [], set()
    for p in points:
        if p["id"] in ids: errs.append(f"duplicate id {p['id']}")
        ids.add(p["id"])
        if p["verification"] == "verified" and p["access"] != "public": errs.append(f"{p['id']}: verified but not public")
        if not p["officialURL"].startswith("https://"): errs.append(f"{p['id']}: officialURL")
        if not p["lastCheckedAt"]: errs.append(f"{p['id']}: lastCheckedAt")
    if errs: raise SystemExit("INVALID:\n" + "\n".join(errs))

def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--inspect", action="store_true"); ap.add_argument("--out", default=os.path.join(HERE, ".."))
    a = ap.parse_args(); cfgs = json.load(open(os.path.join(HERE, "sources.json")))
    if a.inspect:
        for k, c in cfgs.items():
            url, item = layer_url(c); meta, _ = fetch_json(url + "?f=json")
            rows, _ = fetch_json(url + "/query?where=1%3D1&outFields=*&outSR=4326&f=json&resultRecordCount=3")
            write_json(os.path.join(a.out, "inspect", k + ".json"), {"layerURL": url, "item": item, "layer": meta, "rows": rows}); print(k, url)
        return
    report = {"builtAt": now(), "dropped": {}, "kept": {}, "unmappedValues": {}, "warnings": [], "possibleDuplicates": [], "closureMatches": {}}
    pts, sources = [], []
    for k, c in sorted(cfgs.items(), key=lambda x: x[1]["priority"]):
        if c.get("enabled") is False: report["warnings"].append(f"{k}: switched off in sources.json"); continue
        if not c["fields"]: raise SystemExit(f"{k}: {c['todo']}")
        checked = now(); url, _ = layer_url(c); meta, feats, h = fetch_layer(url, c.get("where", "1=1"))
        pts += normalise(k, c, meta, feats, checked, report)
        sources.append({"id": k, "jurisdictionID": "us-ga", "authority": c["authority"], "officialURL": c["officialURL"], "title": c["title"],
                        "retrievedAt": checked, "refreshBy": (dt.date.today() + dt.timedelta(days=REFRESH_DAYS)).isoformat(), "updateIntervalDays": REFRESH_DAYS,
                        "ingestionMethod": "build_access.py from " + url, "rights": c["rights"], "contentHash": h, "reviewStatus": "unreviewed",
                        "notes": f"Public-access evidence: {c['publicEvidence']}. Redistribution: {c['redistribution']}."})
    status, _, page = fetch(json.load(open(os.path.join(HERE, "closures.json")))["url"])
    page_hash = closure_hash(page) if status == 200 else f"unavailable: HTTP {status}"
    reg_path = os.path.join(a.out, "access-id-registry.json"); reg = json.load(open(reg_path)) if os.path.exists(reg_path) else {}
    cl = json.load(open(os.path.join(HERE, "closures.json"))); ok = {k for k, c in cfgs.items() if c["redistribution"] == "yes"}
    # The app repository is public, so its file is built from redistributable sources ALONE. A place that is also in an
    # unlicensed source still appears, without anything taken from that source.
    raw = copy.deepcopy([p for p in pts if p["sourceID"] in ok]); scratch = copy.deepcopy(report)
    pts = merge(pts, report); assign_ids(pts, reg); apply_closures(pts, cl, page_hash, report); validate(pts)
    pub = merge(raw, scratch); assign_ids(pub, reg); apply_closures(pub, cl, page_hash, scratch); validate(pub)
    count = lambda ps, k: {v: sum(p[k] == v for p in ps) for v in sorted({p[k] for p in ps})}
    report["summary"] = {n: {"points": len(ps), **{k: count(ps, k) for k in ("access", "verification", "operation")}} for n, ps in (("public file", pub), ("full file", pts))}
    doc = lambda ps, ss: {"schemaVersion": 1, "version": report["builtAt"][:10], "dataClass": "production", "sources": ss, "points": ps}
    write_json(os.path.join(a.out, "access-us-ga.json"), doc(pub, [s for s in sources if s["id"] in ok]))
    if set(cfgs) - ok: write_json(os.path.join(a.out, "private", "access-us-ga.full.json"), doc(pts, sources))
    write_json(reg_path, reg); write_json(os.path.join(a.out, "access-build-report.json"), report)
    print(json.dumps(report["summary"], indent=1)); print("see access-build-report.json")

if __name__ == "__main__": main()
