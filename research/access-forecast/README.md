# Access and forecast data

Live build of 27 December 2026.

| File | State |
|---|---|
| `access-us-ga.json` | 66 points from federal sources, safe for the public repository; 9 verified as public |
| `private/access-us-ga.full.json` | 839 points including Georgia DNR's; 325 verified. **Do not publish** |
| `coastal-fishing-places-us-ga.json` | 47 coastal piers, bank spots and bridges from DNR's Coastal Resources Division; 3 verified. Not merged into the full set. DNR states no license; published by the owner's decision of 2026-12-27, not with DNR's permission |
| `COVERAGE.md` | What is covered, what is thin and what would need new sources or permission |
| `dnr-live/` | How the app loads DNR's places live: guide, rules, invented test fixture. Safe to publish |
| `stations-us-ga.json` | 433 stations: 364 USGS, 69 NOAA |
| `samples/` | 36 live, unedited responses with `manifest.json` |
| `providers.md` | Provider comparison, checked against live responses |
| `CONTRACT_NOTES.md` | What the app must handle |
| `scripts/` | Builders and 33 offline tests (`python3 scripts/tests/test_builders.py`) |
| `access-build-report.json`, `access-id-registry.json` | Build log and stable IDs. Not for publication. Never delete the registry |

## Refresh
Python 3 only; nothing to install. Run from `scripts/`, on a copy on your own disk, then copy the results back.

1. `python3 build_stations.py` and `python3 build_access.py`, then `python3 build_dnr_live.py`, which refreshes the app's rules and closures.
2. Weekly: `python3 check_closures.py`. If it says CHANGED, compare `closures-page/latest.txt` with `closures-page/compared.txt`, edit `closures.json`, then run it again with `--accept` and the printed hash. If the page can't be read, change nothing. Until then nothing is shown as open.
3. Read `access-build-report.json`: dropped rows, unmapped values, possible duplicates, and closures that matched nothing.

The data is due for a refresh by 26 January 2027. Closures change faster than that.

## Sources and licences

| Source | Terms found | Use |
|---|---|---|
| Georgia DNR, [WRD Water Access Points](https://www.arcgis.com/home/item.html?id=322c16bb0fbe4314aa8493f5b15afc5c) | **None stated.** Empty licence and use-limit fields; DNR's [web policies](https://gadnr.org/webPolicies) give no reuse permission | Private file only |
| [US Forest Service recreation sites](https://www.arcgis.com/home/item.html?id=84b9f46debfa4694950ad42175e82ff8) | US Government work; no-warranty disclaimer, no reuse restriction | Public file, 13 points |
| Corps of Engineers, [Lake Lanier boat ramps](https://www.arcgis.com/home/item.html?id=42ff5c119819496ebec53580a8b5da3a) | US Government work; "APPROVED FOR PUBLIC USE", no-warranty disclaimer | Public file, 53 points, access unconfirmed |
| [Coastal ramps, piers and launches](https://www.arcgis.com/home/item.html?id=63e85166e39642758b08592ee9a2608d) credited to DNR, posted by a third party | Disclaimer only; checked in 2012 | Not used |
| Georgia Tech coastal layer | No licence stated; its server reset our connections | Switched off |
| Corps of Engineers map server, `gis.usace.army.mil` | Not read: it reset every connection | Gap: Corps lakes other than Lanier |
| National Park Service points of interest | US Government data with a disclaimer; its server returned 502 on 27 December | Retry later: it could put these sites in the public file |

## How "public" was decided
- **DNR sites:** DNR's [boater page](https://georgiawildlife.com/boating/boater-resources) says "Georgia has over 140 public boat ramps around the state. Use the map to find boat ramps in your area!". The map draws this layer, but the layer also lists private marinas. So the statement is applied only to ramps DNR runs, plus DNR's Public Fishing Areas.
- **Layer rows run by anyone else** (Corps, counties, cities, Georgia Power) stay `unknown`: DNR is not their managing agency. The two exceptions are below.
- **Forest Service sites:** public only where the agency has the site enabled for its public web pages.
- **National Park Service sites:** public only where the park's own [boating page](https://www.nps.gov/chat/planyourvisit/boating.htm) names them (8 sites).
- **Lake Lanier:** the layer doesn't say which ramps are open to the public, and its status field dates from May 2026, so neither is used.
- The layer's `Draw = Public` field controls what DNR's map displays. It is not treated as proof of public access.
- Fees, permits, hours and amenities stay `unknown` unless the source states them.

## Checks done
- 14 of DNR's coastal ramp pages were compared with the layer. Eight page coordinates agree to within about 320 m. The other six pages look wrong: two are off by exactly one degree of latitude, three share a point far from the ramp, and Redbird Creek repeats Fort McAllister's position. The layer's positions were kept.
- Positions were tested against the state boundary. The three South Carolina rows and one North Carolina marina are excluded.
- The closure rows were compared with the live page by an AI. No person has reviewed them.

## Needs Alec
1. **A legal check before the App Store launch.** On 27 December Alec chose to load DNR's places live from its map service, without bundling them. DNR states no terms for that either; asking DNR remains the way to clear it.
2. **Support contact for the app:** NWS asks apps to identify themselves in the User-Agent, ideally with a contact.
3. **USGS key or small cache server**, only if the keyless limit proves too low.
4. **WeatherKit**, only if wanted later: Apple Developer Program membership.
