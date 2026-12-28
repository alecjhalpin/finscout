#!/usr/bin/env python3
"""Save unedited provider responses to ../samples/<provider>/<name>.<ext>, with samples/manifest.json.
Needs no key. "expect" is the status the documentation implies; a different one is reported, not hidden."""
import json, os, sys, time
from common import fetch, now, sha, write_json
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "samples")
N, C, U = "https://api.weather.gov", "https://api.tidesandcurrents.noaa.gov", "https://api.waterdata.usgs.gov/ogcapi/v1/collections"
D = C + "/api/prod/datagetter?application=OpenDataBuilder&format=json&time_zone=gmt&units=english"
# Query points only, not access locations: north Georgia near Gainesville, and the coast at NOAA's Fort Pulaski station.
PTS = {"inland": "34.20,-83.95", "coast": "32.0347,-80.903"}
PLAN = [("nws", "openapi", N + "/openapi.json", 200),
 ("nws", "alerts-active-ga", N + "/alerts/active?area=GA", 200), ("nws", "alerts-active-amz354", N + "/alerts/active?zone=AMZ354", 200),
 ("nws", "alerts-recent-ga", N + "/alerts?area=GA&limit=25", 200),
 ("nws", "error-point-outside-us", N + "/points/0,0", 404),
 ("nws", "marine-zone-forecast-amz354", N + "/zones/forecast/AMZ354/forecast", None),   # support not confirmed by the docs
 ("noaa-coops", "stations-waterlevels", C + "/mdapi/prod/webapi/stations.json?type=waterlevels", 200),
 ("noaa-coops", "stations-tidepredictions", C + "/mdapi/prod/webapi/stations.json?type=tidepredictions", 200),
 ("noaa-coops", "station-8670870", C + "/mdapi/prod/webapi/stations/8670870.json?expand=details,products,notices,disclaimers", 200),
 ("noaa-coops", "predictions-hilo-8670870", D + "&station=8670870&product=predictions&datum=MLLW&interval=hilo&date=today", 200),
 ("noaa-coops", "water-level-latest-8670870", D + "&station=8670870&product=water_level&datum=MLLW&date=latest", 200),
 ("noaa-coops", "water-temperature-latest-8670870", D + "&station=8670870&product=water_temperature&date=latest", 200),
 ("noaa-coops", "wind-latest-8670870", D + "&station=8670870&product=wind&date=latest", 200),
 ("noaa-coops", "error-unknown-station", D + "&station=0000000&product=water_level&datum=MLLW&date=latest", None),
 ("usgs", "schema-latest-continuous", U + "/latest-continuous/schema?f=json", 200),
 ("usgs", "latest-continuous-ga-temperature", U + "/latest-continuous/items?f=json&state_code=13&parameter_code=00010&limit=1000", 200),
 ("usgs", "latest-continuous-ga-flow", U + "/latest-continuous/items?f=json&state_code=13&parameter_code=00060&limit=1000", 200),
 ("usgs", "latest-continuous-ga-gage-height", U + "/latest-continuous/items?f=json&state_code=13&parameter_code=00065&limit=1000", 200),
 ("usgs", "error-bad-parameter", U + "/latest-continuous/items?f=json&not_a_field=1", None),
 ("nwps", "docs", "https://api.water.noaa.gov/nwps/v1/docs/", None),
 ("ndbc", "activestations", "https://www.ndbc.noaa.gov/activestations.xml", None),
 ("ndbc", "realtime2-41008", "https://www.ndbc.noaa.gov/data/realtime2/41008.txt", 200)]
KEEP = ("date", "content-type", "cache-control", "expires", "last-modified", "etag", "retry-after", "x-ratelimit-limit", "x-ratelimit-remaining")
manifest = []

def rec(provider, name, url, expect):
    try: status, h, body = fetch(url)
    except Exception as e: manifest.append({"provider": provider, "name": name, "url": url, "failed": str(e)}); print("FAILED ", name, e); return None
    ct = h.get("Content-Type", ""); ext = "json" if "json" in ct else "xml" if "xml" in ct else "html" if "html" in ct else "txt"
    p = os.path.join(OUT, provider, f"{name}.{ext}"); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "wb").write(body)
    ok = expect is None or status == expect
    manifest.append({"provider": provider, "file": f"{provider}/{name}.{ext}", "url": url, "status": status, "expected": expect, "asExpected": ok, "retrievedAt": now(),
                     "sha256": sha(body), "bytes": len(body), "headers": {k: v for k, v in h.items() if k.lower() in KEEP}})
    print("ok     " if ok else "CHECK  ", status, name); time.sleep(1.5)
    return json.loads(body) if ext == "json" and status == 200 else None

for label, pt in PTS.items():
    d = rec("nws", f"points-{label}", f"{N}/points/{pt}", 200)
    if not d: continue
    p = d["properties"]
    for name, key in (("forecast", "forecast"), ("forecast-hourly", "forecastHourly"), ("grid", "forecastGridData")): rec("nws", f"{name}-{label}", p[key], 200)
    s = rec("nws", f"stations-{label}", p["observationStations"], 200)
    if s and s["features"]: rec("nws", f"observation-latest-{label}", s["features"][0]["id"] + "/observations/latest", 200)
for row in PLAN: rec(*row)
temp = next((m for m in manifest if m.get("file", "").endswith("ga-temperature.json") and m["status"] == 200), None)
if temp:                                   # history and metadata for a gauge that is really reporting
    fs = json.load(open(os.path.join(OUT, temp["file"])))["features"]
    if fs:
        sid = max(fs, key=lambda f: f["properties"]["time"])["properties"]["monitoring_location_id"]
        rec("usgs", "continuous-24h-temperature", f"{U}/continuous/items?f=json&monitoring_location_id={sid}&parameter_code=00010&time=P1D", 200)
        rec("usgs", "monitoring-location", f"{U}/monitoring-locations/items/{sid}?f=json", 200)
write_json(os.path.join(OUT, "manifest.json"), {"recordedBy": "record_samples.py", "samples": manifest})
bad = [m for m in manifest if m.get("failed") or not m.get("asExpected", True)]
print(f"{len(manifest)} requests, {len(bad)} to check"); sys.exit(bool(bad))
