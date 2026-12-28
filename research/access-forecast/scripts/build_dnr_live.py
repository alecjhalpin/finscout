#!/usr/bin/env python3
"""Write ../dnr-live/: the rules the app applies to Georgia DNR's live response, and a SYNTHETIC fixture with expected results.
Nothing written here contains a DNR record. Run after changing the wrd entry in sources.json or closures.json."""
import copy, json, os, urllib.parse
import build_access as A
from common import now, write_json
H = os.path.dirname(os.path.abspath(__file__)); OUT = os.path.join(H, "..", "dnr-live")
LAYER = "https://services6.arcgis.com/9QlSLDqa0P1cHLhu/arcgis/rest/services/WRD_Water_Access_Points/FeatureServer/0"

def main():
    c = json.load(open(os.path.join(H, "sources.json")))["wrd"]; cl = json.load(open(os.path.join(H, "closures.json")))
    base = ["GlobalID_2", "Name", "Draw", "Waterbody", "WaterType", "County", "Operator", "Status", "YearRound", "MoreInfo", "Link1", "Fee", "Marina", *c["kindFlags"], "Parking", "Restroom", "ADA_Park", "ADA_RR", "ADA_Dock"]
    fields = base + list(c["taxonFlags"])
    query = {"where": "Draw='Public'", "outFields": ",".join(fields), "outSR": 4326, "geometryPrecision": 6, "orderByFields": "FID", "resultOffset": 0, "resultRecordCount": 1000, "f": "json"}
    keep = ("fields", "kindFlags", "dropIf", "publicIf", "openIf", "seasonalIf", "waterClassIf", "agencyNames", "officialHosts", "notes", "permitIf", "factsIf", "taxonFlags")
    rules = {"schemaVersion": 1, "version": now()[:10], "source": {"id": "wrd", "authority": c["authority"], "title": c["title"], "officialURL": c["officialURL"], "rights": "No licence stated by DNR. Loaded live; not bundled or redistributed."},
             "layerURL": LAYER, "query": query, "queryURL": LAYER + "/query?" + urllib.parse.urlencode(query), "requiredFields": base, "minimumPlausibleRows": 600,
             "bounds": {"minLat": A.BBOX[0], "maxLat": A.BBOX[1], "minLon": A.BBOX[2], "maxLon": A.BBOX[3]}, "restrictedText": A.RESTRICTED,
             **{k: c[k] for k in keep}, "closures": {"openValidDays": 8, "url": cl["url"], "comparedAt": cl["comparedAt"], "comparedBy": cl["comparedBy"], "items": cl["items"]}}
    write_json(os.path.join(OUT, "rules.json"), rules)
    def row(i, lat=33.0, **a):
        d = dict.fromkeys(fields, "N"); d.update({"GlobalID_2": f"00000000-0000-0000-0000-{i:012d}", "Name": "Test Landing", "Draw": "Public", "Waterbody": "Test Lake", "WaterType": "Major Reservoir", "County": "Jasper", "Operator": "DNR-WRD", "Status": "Open", "YearRound": "Y", "MoreInfo": " ", "Link1": " ", "Ramp": "Y", "Parking": "U"}); d.update(a)
        return {"attributes": d, "geometry": {"x": -83.5, "y": lat}}
    rows = [row(1, Bluegill="Y", ADA_Park="Y", Link1="https://georgiawildlife.com/test"), row(2, Operator="COE"), row(3, Operator="COE", Status="Closed"), row(4, MoreInfo="Access is restricted to campers", Operator="COE"),
            row(5, Name="Test PFA - Pond", Ramp="N", BankFish="Y"), row(6, YearRound="N", Fee="Y"), row(7, Name="US Highway 1 (SR4)", Waterbody="Ogeechee River", County="Jefferson", WaterType="River"),
            row(8, WaterType="River", County="Glynn", Link1="https://www.gon.com/x"), row(9, Operator="Private", Marina="Y"), row(10, County="McCormick"), row(11, lat=35.01), row(12, Name="Jones Bridge", Operator="NPS"), row(13, Ramp="N", Parking="Y")]
    meta = {"fields": [{"name": n, "type": "esriFieldTypeGlobalID" if n == "GlobalID_2" else "esriFieldTypeString"} for n in fields]}
    rep = {"dropped": {}, "kept": {}, "unmappedValues": {}, "warnings": [], "closureMatches": {}}
    pts = A.normalise("wrd", c, meta, copy.deepcopy(rows), "2026-12-27T03:00:00Z", rep); A.apply_closures(pts, cl, cl["reviewedPageHash"], rep)
    for p in pts: p["id"] = "ga-dnr-" + p["sourceFeatureID"]
    A.validate(pts)
    write_json(os.path.join(OUT, "response.synthetic.json"), {"dataClass": "synthetic", "geometryType": "esriGeometryPoint", "spatialReference": {"wkid": 4326}, "features": rows})
    write_json(os.path.join(OUT, "expected.synthetic.json"), {"dataClass": "synthetic", "fetchedAt": "2026-12-27T03:00:00Z", "dropped": rep["dropped"]["wrd"], "points": pts})
    print(len(rows), "synthetic rows,", len(pts), "expected points,", rep["dropped"]["wrd"])

if __name__ == "__main__": main()
