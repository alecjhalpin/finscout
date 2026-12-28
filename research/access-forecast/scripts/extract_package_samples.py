#!/usr/bin/env python3
"""Copy real provider responses out of the test suites of three open-source packages (unpacked under argv[1]) into ../samples-from-packages/."""
import json, os, sys
import yaml
from common import sha, write_json
SRC, OUT = sys.argv[1], os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "samples-from-packages"); man = []
def put(rel, body, **m):
    p = os.path.join(OUT, rel); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "wb").write(body); json.loads(body)
    man.append({"file": rel, "sha256": sha(body), **m})
c = f"{SRC}/noaa_coops-1.0.1/tests/cassettes/"
def cas(f, want, rel):
    for i in yaml.safe_load(open(c + f))["interactions"]:
        if want in i["request"]["uri"]:
            b = i["response"]["body"]["string"]; b = b if isinstance(b, bytes) else b.encode()
            return put(rel, b, url=i["request"]["uri"], status=i["response"]["status"]["code"], recordedAt=i["response"]["headers"]["Date"][0], fidelity="unedited recording",
                       package="noaa-coops 1.0.1 (Apache-2.0)", headers={k: v for k, v in i["response"]["headers"].items() if k in ("Content-Type", "Cache-Control")})
    raise SystemExit("missing " + rel)
P = "test_station_products/test_data_products[%s].yaml"
for k, r in (("predictions", "predictions-hilo"), ("water_level", "water-level"), ("air_temperature", "air-temperature"), ("wind", "wind"), ("currents", "currents")): cas(P % k, "datagetter", f"noaa-coops/{r}.json")
cas("test_station_products/test_currents_predictions_envelope.yaml", "datagetter", "noaa-coops/currents-predictions.json")
cas("test_station/test_stations_from_bbox.yaml", "stations.json", "noaa-coops/stations-waterlevels.json")
cas("test_station_metadata/test_reference_station_has_datums_and_no_offsets.yaml", "8720030", "noaa-coops/station-8720030-expanded.json")
w = json.load(open(f"{SRC}/dataretrieval-1.5.0/tests/data/waterdata_ogc_fixtures.json"))
for k in ("latest-continuous", "continuous", "daily", "monitoring-locations", "time-series-metadata"):
    put(f"usgs/{k}.json", (json.dumps(w[k], indent=1) + "\n").encode(), url=f"https://api.waterdata.usgs.gov/ogcapi/v1/collections/{k}/items", recordedAt="2026 (see last_modified in the rows)",
        fidelity="real rows, but trimmed to two features, keys sorted, and top-level links/numberMatched/timeStamp removed", package="dataretrieval 1.5.0, published by USGS (CC0-1.0)")
F = f"{SRC}/pynws-2.1.0/tests/fixtures/"
for f, r in (("points", "points"), ("gridpoints_forecast_us", "forecast"), ("gridpoints_forecast_hourly_us", "forecast-hourly"), ("detailed_forecast", "grid"), ("gridpoints_stations", "stations"),
             ("stations_observations_latest", "observation-latest"), ("alerts_active_zone", "alerts-active-zone")):
    put(f"nws/{r}.json", open(F + f + ".json", "rb").read(), url="https://api.weather.gov (exact request not recorded)", recordedAt="2019 to 2022 (see timestamps inside)",
        fidelity="test fixture; the package authors may have trimmed or edited it, and it predates later NWS changes", package="pynws 2.1.0 (MIT, Matthew Flamm)")
write_json(os.path.join(OUT, "manifest.json"), {"warning": "Third-party recordings of real responses. Not Georgia data and not current: use for parser tests only, never in the app's production data.", "samples": man}); print(len(man), "samples")
