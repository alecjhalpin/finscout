"""Offline tests. Every row here is SYNTHETIC: invented names and coordinates, not real access points."""
import copy, datetime as dt, json, os, sys, tempfile, unittest
from unittest import mock
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.dirname(HERE))
import build_access as A, build_stations as B
CFG = json.load(open(os.path.join(HERE, "..", "sources.json")))
FID = [{"name": "OBJECTID", "type": "esriFieldTypeOID"}]
def meta(key, extra=()):
    f = CFG[key]["fields"]; ns = [n for v in f.values() if v for n in ([v] if isinstance(v, str) else v)] + ["security_id", "recarea_enable"]
    return {"fields": FID + [{"name": n, "type": "esriFieldTypeString"} for n in dict.fromkeys(ns)], "maxRecordCount": 1000}
def row(lat, lon, **a): return {"attributes": {"OBJECTID": a.pop("oid", 1), **a}, "geometry": {"x": lon, "y": lat}}
def rep(): return {"dropped": {}, "kept": {}, "unmappedValues": {}, "warnings": [], "possibleDuplicates": [], "closureMatches": {}}
def norm(key, rows, r=None): return A.normalise(key, CFG[key], meta(key), rows, "2026-12-27T03:00:00Z", r if r is not None else rep())
def fs(i=1, lat=33.0, lon=-83.5, **a):
    return row(lat, lon, **{"site_cn": f"T{i}", "public_site_name": "Test Lake Boat Ramp", "site_type": "BOATING SITE", "security_id": "0803", "recarea_enable": "Y", **a})
def gc(i=1, lat=33.0, lon=-83.5, **a): return row(lat, lon, oid=i, **{"NAME": "Test Lake Ramp", "ACCESS_": "Boat Ramp", **a})
def wr(lat=33.0, lon=-83.5, **a):
    return row(lat, lon, **{"GlobalID_2": "T1", "Name": "Test Lake Boat Ramp", "Draw": "Public", "Waterbody": "Test Lake", "WaterType": "Major Reservoir", "County": "Jasper", "Ramp": "Y", "Status": "Open", "Operator": "DNR-WRD", "YearRound": "Y", "Marina": "N", **a})
CL = {"url": "https://example.test/closures", "reviewedPageHash": "h", "items": [{"match": "Test Lake", "county": None, "operation": "closed", "note": "SYNTHETIC"}]}

class Access(unittest.TestCase):
    def test_unstated_facts_stay_unknown(self):
        p = norm("usfs", [fs()])[0]
        self.assertEqual({p["fee"], p["permitRequired"], p["operation"], *p["amenities"].values()}, {"unknown"})
        self.assertIsNone(p["hours"]); self.assertIsNone(p["feeDescription"]); self.assertIsNone(p["waterbodyName"])
    def test_verified_needs_agency_data_and_evidence(self):
        self.assertEqual((norm("usfs", [fs()])[0]["access"], norm("usfs", [fs()])[0]["verification"]), ("public", "verified"))
        g = norm("gcamp", [gc()])[0]; self.assertEqual((g["access"], g["verification"]), ("unknown", "pendingReview"))
    def test_unrecognised_value_is_unknown_and_reported(self):
        r = rep(); p = norm("usfs", [fs(fee_charged="Sometimes")], r)[0]
        self.assertEqual(p["fee"], "unknown"); self.assertEqual(r["unmappedValues"]["usfs"], {"Sometimes": 1})
    def test_drops_are_counted(self):
        r = rep(); rows = [fs(security_id="0801"), fs(lat=10.0), fs(site_type="CAMPGROUND", public_site_name="Test Camp"), fs(public_site_name=None)]
        rows.append({"attributes": fs()["attributes"], "geometry": None})
        self.assertEqual(norm("usfs", rows, r), []); self.assertEqual(sum(r["dropped"]["usfs"].values()), 5)
        r = rep(); self.assertEqual(norm("gcamp", [gc(NAME="Test Harbor", ACCESS_="Marina")], r), [])
    def test_renamed_field_stops_the_build(self):
        with self.assertRaises(RuntimeError): A.normalise("usfs", CFG["usfs"], {"fields": FID}, [fs()], "2026-12-27T03:00:00Z", rep())
    def test_merge_keeps_provenance_and_strong_status(self):
        pts = A.merge(norm("usfs", [fs()]) + norm("gcamp", [gc(lat=33.0003, WATER_BODY="Test Lake", Fees="Yes")]), rep())
        self.assertEqual(len(pts), 1); self.assertEqual(pts[0]["mergedFrom"], [{"sourceID": "gcamp", "sourceFeatureID": "1"}])
        self.assertEqual((pts[0]["waterbodyName"], pts[0]["fee"], pts[0]["access"]), ("Test Lake", "unknown", "public"))
    def test_no_merge_when_far_same_source_or_other_type(self):
        r = rep(); self.assertEqual(len(A.merge(norm("usfs", [fs()]) + norm("gcamp", [gc(lat=33.002)]), r)), 2); self.assertEqual(len(r["possibleDuplicates"]), 1)
        self.assertEqual(len(A.merge(norm("usfs", [fs(1), fs(2)]), rep())), 2)
        self.assertEqual(len(A.merge(norm("usfs", [fs()]) + norm("gcamp", [gc(NAME="Test Lake", ACCESS_="Fishing Pier")]), rep())), 2)
    def test_closure_from_any_source_wins(self):
        a, b = norm("usfs", [fs(seasonal_operational_status="Open")]), norm("gcamp", [gc()]); b[0]["operation"] = "closed"
        self.assertEqual(A.merge(a + b, rep())[0]["operation"], "closed")
    def test_ids_survive_rename_and_reorder(self):
        reg = {}; a = norm("usfs", [fs(1), fs(2, lat=33.5)]); A.assign_ids(a, reg); ids = {p["sourceFeatureID"]: p["id"] for p in a}
        self.assertEqual(len(set(ids.values())), 2)
        b = norm("usfs", [fs(2, lat=33.5, public_site_name="Renamed Ramp"), fs(1)]); A.assign_ids(b, reg)
        self.assertEqual({p["sourceFeatureID"]: p["id"] for p in b}, ids)
    def test_split_records_keep_their_own_stable_id(self):
        reg = {"usfs:T1": "us-ga-access-x", "usfs:T2": "us-ga-access-x"}; runs = []
        for order in ((1, 2), (1, 2)):
            p = norm("usfs", [fs(i, lat=33 + i / 10) for i in order]); A.assign_ids(p, reg); runs.append([x["id"] for x in p])
        self.assertEqual(runs[0], runs[1]); self.assertEqual(len(set(runs[0])), 2)
    def test_open_only_when_closures_page_reviewed(self):
        for h, want in (("h", "open"), ("changed", "unknown")):
            p = norm("wrd", [wr(Name="Other Ramp", Waterbody="Other Lake")]); A.apply_closures(p, CL, h, rep()); self.assertEqual(p[0]["operation"], want)
        p = norm("usfs", [fs()]); A.apply_closures(p, CL, "changed", rep()); self.assertEqual(p[0]["operation"], "closed")
    def test_dnr_layer_speaks_only_for_dnr_ramps_and_pfas(self):
        got = lambda **a: (lambda p: (p["access"], p["verification"], p["operation"]))(norm("wrd", [wr(**a)])[0])
        self.assertEqual(got(), ("public", "verified", "open"))
        self.assertEqual(got(Operator="COE"), ("unknown", "pendingReview", "unknown"))        # someone else's site: DNR's "Open" is not relied on
        self.assertEqual(got(Operator="Private"), ("unknown", "pendingReview", "unknown"))
        self.assertEqual(got(Operator="DNR", Ramp="N", BankFish="Y"), ("unknown", "pendingReview", "open"))
        self.assertEqual(got(Operator="DNR", Ramp="N", BankFish="Y", Name="Test PFA - Pond")[0], "public")
        self.assertEqual(got(Operator="COE", Status="Closed")[2], "closed"); self.assertEqual(got(YearRound="N")[2], "seasonal")
        self.assertEqual(got(MoreInfo="Access is restricted to campers")[:2], ("restricted", "pendingReview"))
    def test_dnr_layer_drops_hidden_marina_and_out_of_state(self):
        r = rep(); self.assertEqual(norm("wrd", [wr(Draw="No"), wr(County="McCormick"), wr(Marina="Y", Operator="Private"), wr(lat=35.01)], r), []); self.assertEqual(sum(r["dropped"]["wrd"].values()), 4)
    def test_dnr_links_notes_species_and_water(self):
        p = norm("wrd", [wr(Link1="https://www.gon.com/x", MoreInfo="a@b.test", Bluegill="Y", WaterType="River", County="Glynn", ADA_Park="Y")])[0]
        self.assertEqual(p["officialURL"], CFG["wrd"]["officialURL"]); self.assertEqual(p["targetTaxonIDs"], ["itis-168141"]); self.assertEqual(p["waterClasses"], [])
        self.assertEqual((p["notes"], p["amenities"]["wheelchairAccessible"]), ("DNR lists accessible parking (Y).", "unknown"))
        self.assertFalse(A.official("https://evil-georgiawildlife.com/x", CFG["wrd"]["officialHosts"]))
    def test_permit_only_where_dnr_states_it(self):
        self.assertEqual([norm("wrd", [wr(Name=n)])[0]["permitRequired"] for n in ("Test PFA - Pond", "Test Landing")], ["yes", "unknown"])
    def test_park_service_sites_need_the_parks_own_page(self):
        a, b = [norm("wrd", [wr(Name=n, Operator="NPS")])[0] for n in ("Jones Bridge", "East Palisades")]
        self.assertEqual((a["verification"], b["verification"], b["hours"]), ("verified", "pendingReview", None)); self.assertIn("nps.gov", a["officialURL"])
    def test_parks_and_wildlife_areas_need_their_own_page(self):
        got = lambda n, **a: norm("wrd", [wr(**{"Name": n, "Operator": "DNR", "Ramp": "N", "BankFish": "Y", **a})])[0]
        p = got("Vogel SP"); self.assertEqual((p["verification"], p["hours"], p["officialURL"]), ("verified", "Park open 7 a.m. to 10 p.m.", "https://gastateparks.org/Vogel"))
        self.assertEqual(got("Tuckahoe WMA - Test Lake")["verification"], "verified")
        for n in ("Test SP", "Test WMA", "Unicoi SP", "Mayhaw WMA", "Ossabaw Island WMA", "Buck Shoals WMA", "Arrowhead WMA", "Smithgall Woods SP", "Warwoman Creek"): self.assertEqual(got(n)["verification"], "pendingReview", n)
        for n in ("John Tanner SP", "Bobby Brown SP Day Use"): self.assertEqual(got(n, Operator="DNR-PRHS", Ramp="Y")["access"], "unknown", n)      # now run by counties
        self.assertEqual([got(n, Operator="COE", Ramp="Y")["access"] for n in ("Vogel SP", "Tuckahoe WMA - Test Lake", "Horse Creek WMA")], ["unknown"] * 3)
    def test_refuge_sites_need_the_refuges_own_page(self):
        self.assertEqual([norm("wrd", [wr(Name=n, Operator="USFWS")])[0]["access"] for n in ("Barbour River Landing", "Okefenokee NWR", "Bradley Impoundment", "Banks Lake")], ["public", "public", "unknown", "unknown"])
    def test_special_days_beat_the_area_hours(self):
        h = lambda n: norm("wrd", [wr(Name=n)])[0]["hours"]
        self.assertIn("24 hours", h("Silver Lake WMA Frog Pond")); self.assertIn("July and August", h("Silver Lake WMA Panic Pond")); self.assertIn("Thursday", h("Silver Lake WMA House Pond"))
        self.assertIn("1st to 10th", h("Rocky Mountain PFA - Heath Lake")); self.assertNotIn("1st", h("Rocky Mountain PFA - Antioch East")); self.assertIn("sunset", h("Big Lazer PFA")); self.assertIsNone(h("Test Landing"))
    def test_pass_wording_per_area(self):
        g = lambda n: (lambda p: (p["permitRequired"], p["permitDescription"] or ""))(norm("wrd", [wr(Name=n)])[0])
        self.assertIn("under 16", g("Marben PFA - Dove")[1]); self.assertNotIn("under 16", g("Marben PFA - Teal")[1]); self.assertIn("reservation", g("Smithgall Woods SP")[1]); self.assertIn("child", g("Arrowhead WMA")[1])
        self.assertEqual([g(n)[0] for n in ("West Point WMA", "Lake Seminole WMA Desser Tract", "Oconee WMA", "Coosawattee-Carters Lake WMA", "Chattahoochee Fall Line WMA")], ["no", "no", "yes", "unknown", "yes"])
    def test_managing_agency_record_settles_access(self):
        p = A.merge(norm("wrd", [wr(Operator="USFS")]) + norm("usfs", [fs()]), rep()); self.assertEqual((len(p), p[0]["access"], p[0]["verification"]), (1, "public", "verified"))
    def test_lanier_test_and_private_rows_never_ship(self):
        l = lambda **a: row(34.2, -83.9, **{"GlobalID": "T", "featureName": "Test Ramp", "featureDescription": None, "managedBy": "USACE", "isUserFeeRequired": "tbd", **a})
        r = rep(); self.assertEqual(len(norm("lanier", [l(), l(featureDescription="TEST"), l(managedBy=None), l(featureDescription="For official USACE use only")], r)), 1); self.assertEqual(r["unmappedValues"]["lanier"], {})
    def test_restroom_wording(self):
        for v, want in (("Vault toilet(s)", "yes"), ("No restroom available", "no"), (None, "unknown")): self.assertEqual(norm("usfs", [fs(restroom_availability=v)])[0]["amenities"]["restrooms"], want)
    def test_real_closure_patterns(self):
        items = {**CL, "items": json.load(open(os.path.join(HERE, "..", "closures.json")))["items"]}
        for n, w, c, want in (("US Highway 1 (SR4)", "Ogeechee River", "Jefferson", "closed"), ("Spring Bluff (US 17)", "Ogeechee River", "Jefferson", "open"), ("Paradise PFA - Lake Bobben", "Lake Bobben", "Berrien", "closed"), ("Paradise PFA - Lake Patrick", "Lake Patrick", "Berrien", "open")):
            p = norm("wrd", [wr(Name=n, Waterbody=w, County=c)]); A.apply_closures(p, items, "h", rep()); self.assertEqual(p[0]["operation"], want, n)
    def test_closure_hash_ignores_menus_but_not_notices(self):
        pg = lambda menu, n: f"<p>{menu}</p><h1>Alerts &amp; Closures</h1> Last Updated 1 <b>{n}</b> What License Do I Need?<i>{menu}</i>".encode()
        self.assertEqual(A.closure_hash(pg("a", "x")), A.closure_hash(pg("b", "x"))); self.assertNotEqual(A.closure_hash(pg("a", "x")), A.closure_hash(pg("a", "y")))
    def test_validation_rejects_verified_non_public(self):
        p = norm("usfs", [fs()]); A.assign_ids(p, {}); A.validate(p); p[0]["access"] = "unknown"
        with self.assertRaises(SystemExit): A.validate(p)
    def test_paging_and_count_check(self):
        rows = [fs(i) for i in range(5)]
        def fake(short):
            def f(url, **k):
                q = dict(x.split("=", 1) for x in url.split("?")[1].split("&"))
                if "/query" not in url: d = {**meta("usfs"), "maxRecordCount": 2}
                elif q.get("returnCountOnly"): d = {"count": 5}
                else: o = int(q["resultOffset"]); d = {"features": (rows[:3] if short else rows)[o:o + int(q["resultRecordCount"])]}
                return d, json.dumps(d).encode()
            return f
        with mock.patch.object(A.time, "sleep"):
            with mock.patch.object(A, "fetch_json", fake(False)): self.assertEqual(len(A.fetch_layer("https://x.test/0")[1]), 5)
            with mock.patch.object(A, "fetch_json", fake(True)), self.assertRaises(RuntimeError): A.fetch_layer("https://x.test/0")
    def test_whole_build_keeps_unlicensed_rows_out_of_the_public_file(self):
        cfg = {k: copy.deepcopy(CFG[k]) for k in ("usfs", "gcamp")}; tmp = tempfile.mkdtemp(); cfg["gcamp"]["enabled"] = True
        json.dump(cfg, open(f"{tmp}/sources.json", "w")); json.dump(CL, open(f"{tmp}/closures.json", "w"))
        def layer(url, *where): k = "gcamp" if "gatech" in url else "usfs"; return meta(k), [gc(lat=34.0, NAME="Coast Test")] if k == "gcamp" else [fs()], "sha256:t"
        with mock.patch.object(A, "HERE", tmp), mock.patch.object(A, "fetch_layer", layer), mock.patch.object(A, "fetch", lambda u: (200, {}, b"<p>x</p>")), mock.patch.object(sys, "argv", ["x", "--out", f"{tmp}/out"]): A.main()
        pub, full = json.load(open(f"{tmp}/out/access-us-ga.json")), json.load(open(f"{tmp}/out/private/access-us-ga.full.json"))
        self.assertEqual([p["sourceID"] for p in pub["points"]], ["usfs"]); self.assertEqual(len(full["points"]), 2); self.assertEqual([s["id"] for s in pub["sources"]], ["usfs"])
        self.assertEqual(pub["points"][0]["operation"], "closed")
    def test_unmapped_source_refuses_to_build(self):
        tmp = tempfile.mkdtemp(); json.dump({"wrd": {**CFG["wrd"], "fields": None, "todo": "run --inspect"}}, open(f"{tmp}/sources.json", "w"))
        with mock.patch.object(A, "HERE", tmp), mock.patch.object(sys, "argv", ["x"]), self.assertRaises(SystemExit) as e: A.main()
        self.assertIn("--inspect", str(e.exception))

class ClosureCheck(unittest.TestCase):
    def test_renews_only_when_unchanged_and_readable(self):
        import check_closures as C
        pg = lambda n: f"Alerts &amp; Closures Last Updated {n} What License Do I Need".encode(); h = lambda n: A.closure_hash(pg(n))
        tmp = tempfile.mkdtemp(); f = f"{tmp}/closures.json"; old = {**CL, "reviewedPageHash": h("a"), "comparedAt": "OLD"}
        def run(resp, accept=None):
            with open(f, "w") as o: json.dump(old, o)
            with mock.patch.multiple(C, P=f, N=f"{tmp}/n", fetch=lambda *a, **k: resp), mock.patch.object(C.subprocess, "run"): code = C.main(accept)
            with open(f) as i: return code, json.load(i)["comparedAt"] != "OLD"
        self.assertEqual(run((200, {}, pg("a"))), (0, True)); self.assertEqual(run((200, {}, pg("b"))), (3, False)); self.assertEqual(run((200, {}, pg("b")), h("b")), (0, True))
        self.assertEqual(run((503, {}, b"")), (2, False)); self.assertEqual(run((200, {}, b"<p>redesigned</p>")), (2, False)); self.assertEqual(run((200, {}, pg("c")), h("b")), (3, False))

class Stations(unittest.TestCase):
    def series(self, sid, time, value="1"): return {"properties": {"monitoring_location_id": sid, "time": time, "value": value}}
    def test_usgs_drops_wells_stale_and_null(self):
        loc = lambda i, t: {"id": f"USGS-{i}", "geometry": {"coordinates": [-83.0, 33.0]}, "properties": {"monitoring_location_number": i, "monitoring_location_name": f"TEST {i}", "site_type_code": t}}
        places = {"features": [loc("1", "ST"), loc("2", "GW"), loc("3", "ST"), loc("4", "ST-TS")]}
        t = "2026-12-26T10:00:00+00:00"
        latest = {"00010": {"features": [self.series("USGS-1", t), self.series("USGS-2", t), self.series("USGS-3", "2026-01-01T00:00:00+00:00"), self.series("USGS-4", t, None)]}, "00060": {"features": [self.series("USGS-1", t)]}}
        out = B.usgs(latest, places, dt.date(2026, 12, 27)); self.assertEqual(list(out), ["USGS-1"]); self.assertEqual(out["USGS-1"]["parameters"], ["waterTemperature", "flow"])
    def test_real_recorded_shapes(self):
        d = os.path.join(HERE, "..", "..", "samples-from-packages"); l = lambda p: json.load(open(os.path.join(d, p)))
        st = {}; B.coops(l("noaa-coops/stations-waterlevels.json"), ["waterLevel"], st); self.assertEqual(sorted(st), ["8670870", "8679598"])
        for k in ("monitoring_location_id", "time", "value"): self.assertIn(k, l("usgs/latest-continuous.json")["features"][0]["properties"])
        for k in ("monitoring_location_number", "monitoring_location_name", "site_type_code"): self.assertIn(k, l("usgs/monitoring-locations.json")["features"][0]["properties"])

class Recorder(unittest.TestCase):
    def test_saves_raw_bytes_and_reports_surprises(self):
        import common, time
        d = os.path.join(HERE, "..", "..", "samples-from-packages"); read = lambda p: open(os.path.join(d, p), "rb").read(); tmp = tempfile.mkdtemp()
        def fake(url, **k):
            if "/points/0,0" in url: return 404, {"Content-Type": "application/problem+json"}, b'{"status":404}'
            if "/points/" in url: return 200, {"Content-Type": "application/geo+json"}, read("nws/points.json")
            if "/stations" in url and "gridpoints" in url: return 200, {"Content-Type": "application/geo+json"}, read("nws/stations.json")
            if "parameter_code=00010" in url: return 200, {"Content-Type": "application/geo+json", "X-RateLimit-Limit": "9"}, read("usgs/latest-continuous.json")
            if "AMZ354/forecast" in url: raise OSError("synthetic outage")
            return 503, {"Content-Type": "text/html"}, b"<p>synthetic</p>"
        src = open(os.path.join(HERE, "..", "record_samples.py")).read().replace('os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "samples")', repr(tmp))
        with mock.patch.object(common, "fetch", fake), mock.patch.object(time, "sleep"), self.assertRaises(SystemExit) as e: exec(compile(src, "record_samples.py", "exec"), {"__name__": "x"})
        self.assertTrue(e.exception.code); m = json.load(open(f"{tmp}/manifest.json"))["samples"]
        self.assertEqual(open(f"{tmp}/nws/points-coast.json", "rb").read(), read("nws/points.json"))
        by = {x.get("file", x.get("name")): x for x in m}; self.assertTrue(by["nws/error-point-outside-us.json"]["asExpected"]); self.assertIn("synthetic outage", by["marine-zone-forecast-amz354"]["failed"])
        self.assertFalse(by["nws/openapi.html"]["asExpected"]); self.assertIn("usgs/monitoring-location.html", by)

if __name__ == "__main__": unittest.main()
