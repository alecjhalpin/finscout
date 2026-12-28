# Georgia fishing location coverage

Measured 2026-12-27 on the full Georgia set: 839 places, which is what the app gets when it loads DNR's places live. The set bundled in the public repository is much smaller: 66 places, 9 of them verified.

**In short:** boat ramps run by the state are well covered. The weak spots are the big federal lakes, Georgia Power lakes, county and city parks, metro Atlanta, the north Georgia mountains, and shore fishing on the coast.

"Verified" means the agency that manages the place says, on its own page or in its own data, that the public can use it. An AI did these checks. No person has reviewed them, and nobody has visited the places.

## Status of the 839 places

| Status | Before this review | Now |
|---|---|---|
| Verified | 269 | 320 |
| Unverified | 555 | 504 |
| Restricted | 7 | 7 |
| Closed | 8 | 8 |

Five of the 8 closed places are also verified as public, so 325 records carry the verified mark (274 before). Three places lost it: John Tanner (1) and Bobby Brown (2). DNR's map still calls them state parks, but the state parks website no longer has a page for either.

## Where it is thin

| Region | Places | Verified | Unverified | Restricted | Closed |
|---|---|---|---|---|---|
| North Georgia mountains and foothills | 166 | 31 | 131 | 4 | 0 |
| Metro Atlanta, Athens and Augusta band | 267 | 92 | 168 | 3 | 4 |
| Middle Georgia | 150 | 64 | 85 | 0 | 1 |
| South Georgia, west | 74 | 36 | 37 | 0 | 1 |
| South Georgia, east | 110 | 61 | 47 | 0 | 2 |
| Six coastal counties | 72 | 36 | 36 | 0 | 0 |

The regions are latitude and longitude bands drawn for this report, not official ones. In the 11 core metro Atlanta counties, 16 of 85 places are verified, and 8 of those are National Park Service sites on the Chattahoochee.

Of Georgia's 159 counties, 18 have no place at all and 36 more have places but none verified.

**Waters with many places and few verified**

| Water | Places | Verified | Who runs most of them |
|---|---|---|---|
| Lake Lanier | 47 | 2 | Army Corps, counties |
| Clarks Hill Lake | 35 | 11 | Army Corps |
| Lake Hartwell | 27 | 4 | Army Corps |
| Allatoona Lake | 23 | 2 | Army Corps |
| West Point Lake | 23 | 1 | Army Corps |
| Lake Seminole | 18 | 2 | Army Corps |
| Lake Oconee | 14 | 1 | Georgia Power, private marinas |
| Lake Sinclair | 12 | 3 | Georgia Power, private marinas |
| Etowah River | 11 | 2 | mixed |
| Carters Lake, Toccoa River | 6 each | 0 | Army Corps, mixed |
| Lake Blue Ridge, Ohoopee River, Tallapoosa River | 4 each | 0 | mixed |

Well covered: Altamaha River (20 of 24), Savannah River (10 of 15), Lake Richard Russell (10 of 10), Flint River (12 of 18).

**Kinds of access** (a place can have several)

| Kind | Verified | Unverified |
|---|---|---|
| Boat ramp | 254 | 350 |
| Canoe or carry-in launch | 287 | 372 |
| Bank fishing | 275 | 425 |
| Dock | 105 | 195 |
| Fishing pier | 50 | 62 |
| Shore only, with no ramp or launch | 21 | 86 |

**The coast is almost all boat ramps.** Of 46 places on water marked tidal, 7 list bank fishing and none lists a pier. Well-known piers such as Tybee, St. Simons and Jekyll are missing.

## How often the details are known

| Detail | Known, of 839 | Note |
|---|---|---|
| Fee or no fee | 775 | 395 yes, 380 no |
| What the fee costs | 9 | |
| Restrooms | 718 | 317 yes, 401 no |
| Parking | 621 | |
| Fish species | 817 | |
| Hours | 128 | 14 before this review |
| Pass or permit | 114 | 41 before this review |
| Lighting | 6 | |
| Wheelchair access | 0 | DNR's notes on accessible parking, restrooms and docks are shown as notes instead |
| Fish cleaning station | 0 | |

"Open or closed today" is unknown for 441 places. Only DNR's own places can read as open, and only while the weekly closures check is current.

## What this review filled

- 54 places newly verified, 3 withdrawn: 19 at state parks, 32 in wildlife management areas, 3 at US Fish and Wildlife Service refuges. The pages are listed at the end.
- Hours for all but a few state parks, the public fishing areas and Barbour River Landing. These are the hours of the park or area.
- Limits that would send people out on the wrong day: Heath Lake (1st to 10th of the month), Panic Pond (Saturday to Monday, closed July and August), House Pond (Thursday to Saturday), Dove Pond (under 16 only), Arrowhead (adults need a child with them), Smithgall Woods (reservation, set days).
- Which wildlife management areas need a pass and which do not.
- A separate list of 47 coastal fishing places from DNR's Coastal Resources Division: 35 piers, 7 bank spots, 5 bridges and catwalks. 22 are more than 500 m from anything already in the set. It gives restrooms for 22, fish cleaning for 6 and accessible fishing for 32. Only 3 are verified, because the list does not say who manages the rest. It is in `coastal-fishing-places-us-ga.json`. DNR states no license for it; the owner decided on 2026-12-27 to add it to the app. The counts above leave it out.

Left unverified on purpose: DNR trout streams (DNR warns that most trout water crosses private land); Buck Shoals (youth events only); Arrowhead and Smithgall Woods (limits above); Ossabaw (quota hunts only); Sapelo (ferry or private boat); Tallulah Gorge (work under way at the lake's day-use area); Unicoi and Amicalola Falls (their pages now belong to the lodges and could not be read for fishing); wildlife areas whose page does not list fishing.

## What needs a new source or permission

| Gap | Places affected | What it needs |
|---|---|---|
| Army Corps lakes | 143, none verified | The Corps map server drops every connection from here. The Recreation.gov data service needs a free key, which means an account in your name |
| Coastal piers and bank spots | 47 | Going into the app by the owner's decision of 2026-12-27. DNR's permission is still worth getting before the App Store launch |
| County and city parks | 164, none verified | Each government's own page; none of those sites is on the allowed list, and each covers only a few places |
| Forest Service | 35 unverified | The forest's own web pages (www.fs.usda.gov is not on the allowed list) |
| Georgia Power lakes | 26, none verified | Georgia Power's recreation pages, and its terms |
| Fort Stewart | 16, none verified | The base's own access rules; expect a permit |
| National Park Service | 4 unverified | Its map server was failing (error 502); worth retrying |
| Fee amounts, lighting, wheelchair access, fish cleaning | nearly all | No reachable source states them per place |
| DNR places in the public repository | about 770 | DNR's written permission. Live loading works without storing them |

Best value first: the Corps key (143 places on the busiest lakes), then county and city park pages for the busiest areas.

## Pages used as evidence, read 2026-12-27

| Page | What it lists |
|---|---|
| [AHStephens](https://gastateparks.org/AHStephens) | Things To Do & See: … Fishing |
| [BlackRockMountain](https://gastateparks.org/BlackRockMountain) | Things To Do & See: … Fishing |
| [FortMountain](https://gastateparks.org/FortMountain) | Things To Do & See: … Fishing |
| [FDRoosevelt](https://gastateparks.org/FDRoosevelt) | Things To Do & See: … Fishing |
| [GeneralCoffee](https://gastateparks.org/GeneralCoffee) | Things To Do & See: … Fishing |
| [HardLaborCreek](https://gastateparks.org/HardLaborCreek) | Things To Do & See: … Fishing |
| [HighFalls](https://gastateparks.org/HighFalls) | Things To Do & See: … Fishing |
| [JackHill](https://gastateparks.org/JackHill) | Things To Do & See: … Fishing |
| [JamesHFloyd](https://gastateparks.org/JamesHFloyd) | Things To Do & See: … Fishing |
| [PanolaMountain](https://gastateparks.org/PanolaMountain) | Things To Do & See: … Fishing |
| [SweetwaterCreek](https://gastateparks.org/SweetwaterCreek) | Things To Do & See: … Fishing |
| [VictoriaBryant](https://gastateparks.org/VictoriaBryant) | Things To Do & See: … Fishing |
| [Vogel](https://gastateparks.org/Vogel) | Things To Do & See: … Fishing |
| [WatsonMillBridge](https://gastateparks.org/WatsonMillBridge) | Things To Do & See: … Fishing |
| [altama-plantation-wma](https://georgiawildlife.com/altama-plantation-wma) | Activities: Fishing |
| [bf-grant-wma](https://georgiawildlife.com/bf-grant-wma) | Activities: Lake Fishing |
| [blanton-creek-wma](https://georgiawildlife.com/blanton-creek-wma) | Activities: River Fishing |
| [broad-river-wma](https://georgiawildlife.com/broad-river-wma) | Activities: River Fishing |
| [chickasawhatchee-wma](https://georgiawildlife.com/chickasawhatchee-wma) | Activities: Fishing |
| [doerun-pitcherplant-bog-wma](https://georgiawildlife.com/doerun-pitcherplant-bog-wma) | Activities: Lake Fishing |
| [elmodel-wma](https://georgiawildlife.com/elmodel-wma) | Activities: Creek Fishing |
| [flint-river-wma](https://georgiawildlife.com/flint-river-wma) | Activities: Fishing |
| [germany-creek-wma](https://georgiawildlife.com/germany-creek-wma) | Activities: Lake Fishing |
| [griffin-ridge-wma](https://georgiawildlife.com/griffin-ridge-wma) | Activities: Lake Fishing |
| [jl-lester-wma](https://georgiawildlife.com/jl-lester-wma) | Activities: Lake Fishing |
| [keg-creek-wma](https://georgiawildlife.com/keg-creek-wma) | Activities: Lake Fishing |
| [lake-russell-wma](https://georgiawildlife.com/lake-russell-wma) | Activities: Lake Fishing |
| [lower-broad-river-wma](https://georgiawildlife.com/lower-broad-river-wma) | Activities: Lake Fishing |
| [mcgraw-ford-wma](https://georgiawildlife.com/mcgraw-ford-wma) | Activities: Fishing |
| [oconee-wma](https://georgiawildlife.com/oconee-wma) | Activities: Lake Fishing |
| [paulding-forest-wma](https://georgiawildlife.com/paulding-forest-wma) | Activities: Lake Fishing |
| [phinizy-swamp-wma](https://georgiawildlife.com/phinizy-swamp-wma) | Activities: Fishing |
| [townsend-wma](https://georgiawildlife.com/townsend-wma) | Activities: Lake Fishing |
| [tuckahoe-wma](https://georgiawildlife.com/tuckahoe-wma) | Activities: Lake Fishing |
| [west-point-wma](https://georgiawildlife.com/west-point-wma) | Activities: Lake Fishing |
| [big-hammock-wma](https://georgiawildlife.com/big-hammock-wma) | Activities: Lake Fishing ; Facilities: Boat Ramp |
| [horse-creek-wma](https://georgiawildlife.com/horse-creek-wma) | Activities: Lake Fishing ; Facilities: Boat Ramp |
| [Okefenokee refuge fishing](https://www.fws.gov/refuge/okefenokee/visit-us/activities/fishing) | "three access points that provide boat ramps", including Suwannee Canal and Kingfisher Landing |
| [Harris Neck refuge fishing](https://www.fws.gov/refuge/harris-neck/visit-us/activities/fishing) | Barbour River Landing, open 24 hours with a 72-hour limit |
| [Coastal fishing locations](https://coastalgadnr.org/ADAFishing) | the 47 coastal places, with a PDF table of coordinates |
