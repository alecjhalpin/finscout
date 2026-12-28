#!/usr/bin/env python3
"""Build stations-us-ga.json.   build_stations.py            live
                                build_stations.py --coops-file F --retrieved-at T   NOAA stations only, from a saved MDAPI stations.json"""
import argparse, datetime as dt, json, os
from common import fetch_json, now, sha, write_json
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "stations-us-ga.json")
M = "https://api.tidesandcurrents.noaa.gov/mdapi/prod/webapi/stations.json"
U = "https://api.waterdata.usgs.gov/ogcapi/v1/collections"
PARAMS = {"00010": "waterTemperature", "00060": "flow", "00065": "gageHeight"}
# USGS site types that are surface water. Anything else (wells, pipes) is dropped.
WATER = {"ST": ["freshwater"], "LK": ["freshwater"], "ST-CA": ["freshwater"], "ST-TS": ["tidal"], "ES": ["tidal"], "OC-CO": ["saltwater"]}

def coops(doc, params, into):
    for s in doc["stations"]:
        if s.get("state") != "GA": continue
        r = into.setdefault(s["id"], {"id": f"noaa-{s['id']}", "provider": "noaaTides", "name": s["name"], "latitude": s["lat"], "longitude": s["lng"],
            "waterbodyName": None, "waterClasses": ["tidal"] if s.get("tidal") or params == ["tidePrediction"] else [], "parameters": [],
            "officialURL": f"https://tidesandcurrents.noaa.gov/stationhome.html?id={s['id']}"})
        r["parameters"] += [p for p in params if p not in r["parameters"]]

def usgs(latest, places, today):
    """latest: {parameter: FeatureCollection}. A series whose newest reading is over 7 days old is not offered."""
    names, out = {f["id"]: f for f in places["features"]}, {}
    for code, fc in latest.items():
        for f in fc["features"]:
            p, sid = f["properties"], f["properties"]["monitoring_location_id"]; loc = names.get(sid)
            if not loc or p.get("value") is None or loc["properties"]["site_type_code"] not in WATER: continue
            if (today - dt.date.fromisoformat(p["time"][:10])).days > 7: continue
            lon, lat = loc["geometry"]["coordinates"][:2]
            r = out.setdefault(sid, {"id": "usgs-" + loc["properties"]["monitoring_location_number"], "provider": "usgs", "name": loc["properties"]["monitoring_location_name"],
                "latitude": lat, "longitude": lon, "waterbodyName": None, "waterClasses": WATER[loc["properties"]["site_type_code"]], "parameters": [],
                "officialURL": f"https://waterdata.usgs.gov/monitoring-location/{sid}/"})
            if PARAMS[code] not in r["parameters"]: r["parameters"].append(PARAMS[code])
    return out

def pages(url):
    feats, raw = [], b""
    while url:
        d, b = fetch_json(url); feats += d["features"]; raw += b
        url = next((l["href"] for l in d.get("links", []) if l["rel"] == "next"), None) if d["features"] else None
    return {"features": feats}, raw

def source(i, authority, url, title, at, h, rights, notes=None):
    return {"id": i, "jurisdictionID": "us-ga", "authority": authority, "officialURL": url, "title": title, "retrievedAt": at, "updateIntervalDays": 30,
            "refreshBy": (dt.date.fromisoformat(at[:10]) + dt.timedelta(days=30)).isoformat(), "ingestionMethod": "build_stations.py",
            "rights": rights, "contentHash": h, "reviewStatus": "unreviewed", "notes": notes}

def main():
    a = argparse.ArgumentParser(); a.add_argument("--coops-file"); a.add_argument("--retrieved-at"); a = a.parse_args()
    st, src = {}, []; pd = "Public domain unless annotated otherwise. NOS asks for attribution."
    if a.coops_file:
        raw = open(a.coops_file, "rb").read(); coops(json.loads(raw), ["waterLevel"], st)
        src = [source("noaa-coops-mdapi", "NOAA CO-OPS", M, "CO-OPS station metadata", a.retrieved_at, sha(raw), pd, "INTERIM: water-level stations only, from a response recorded by the noaa-coops package tests. Tide prediction and USGS stations are missing until the live build runs.")]
        rows = list(st.values())
    else:
        h = b""
        for t, ps in (("waterlevels", ["waterLevel"]), ("tidepredictions", ["tidePrediction"])):
            try: d, b = fetch_json(f"{M}?type={t}")
            except RuntimeError as e:
                if t in ("waterlevels", "tidepredictions"): raise
                print("skipped optional type", t, e); continue
            coops(d, ps, st); h += b
        for i, r in st.items():             # MDAPI has no reliable type for these, so ask each live station for its newest reading
            if "waterLevel" not in r["parameters"]: continue
            for product, p in (("water_temperature", "waterTemperature"), ("wind", "wind")):
                try:
                    d, _ = fetch_json(f"https://api.tidesandcurrents.noaa.gov/api/prod/datagetter?station={i}&product={product}&date=latest&units=english&time_zone=gmt&format=json&application=OpenDataBuilder")
                    if d.get("data"): r["parameters"].append(p)
                except RuntimeError as e: print("not reported:", i, product, e)
        src.append(source("noaa-coops-mdapi", "NOAA CO-OPS", M, "CO-OPS station metadata", now(), sha(h), pd))
        latest, h = {}, b""
        for code in PARAMS: latest[code], b = pages(f"{U}/latest-continuous/items?f=json&state_code=13&parameter_code={code}&limit=5000"); h += b
        places, b = pages(f"{U}/monitoring-locations/items?f=json&state_code=13&agency_code=USGS&limit=10000&properties=monitoring_location_number,monitoring_location_name,site_type_code"); h += b
        g = usgs(latest, places, dt.date.today())
        if not g: raise SystemExit("no USGS stations: check the filters against the live schema")
        src.append(source("usgs-water-data", "U.S. Geological Survey", U, "Water Data OGC API", now(), sha(h), "Public domain. Credit: U.S. Geological Survey."))
        rows = list(st.values()) + list(g.values())
    rows.sort(key=lambda r: r["id"])
    write_json(OUT, {"schemaVersion": 1, "version": src[0]["retrievedAt"][:10], "dataClass": "production", "sources": src, "stations": rows}); print(len(rows), "stations")

if __name__ == "__main__": main()
