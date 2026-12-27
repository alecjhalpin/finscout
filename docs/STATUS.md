# Feature status

**Works** means built, compiled and shown working at least in part by an automated test, either of the logic or on a simulator. Not every button has its own screen test; [TEST_REPORT.md](TEST_REPORT.md) lists what was run and what was not. **Needs a phone** means built, but a simulator cannot prove it.

| Area | Feature | State |
|---|---|---|
| Explore | Map, list, search, filters, saved places, details, directions | Works |
| Explore | Georgia DNR places read live, federal fallback, closures refresh | Works |
| Forecast | Hourly weather, observation, warnings, tides, river gauge, sun and moon | Works |
| Forecast | Experimental activity rating | Works, labelled as an experiment |
| Scan | Camera, light, zoom, focus | Needs a phone |
| Scan | Photo import, quality checks | Works |
| Scan | Automatic identification | **Not available.** No model has passed review |
| Scan | Species search and confirmation, unknown fish | Works |
| Rules | Evaluator with reasons, sources and bag questions | Works |
| Rules | Positive answer for a real Georgia catch | **Off** until a person reviews the rules |
| Measure | Typed length and weight, length method | Works |
| Measure | Estimate from a photo with a ruler | Works; accuracy not tested on real fish |
| Measure | AR or LiDAR | Not built |
| Journal | Catches, trips, bag, search, filters, stats, bests, private map, edit, delete, undo | Works |
| Journal | CSV export, catch card without a position | Works |
| Profile | Units, home state, gear, coverage, sources, privacy, delete everything | Works |
| Profile | Licence reminders | Needs a phone to see the notification |
| Species | Two fish compared side by side | Works |
| Species | Guide to 204 Georgia fish, 197 with pictures, offline search | Works; no expert has checked the photos |
| Data | Signed remote rule updates | Not built |
| Business | Subscriptions, accounts, sync, sharing with friends, widgets, Apple Watch | Not built |

# Roadmap
1. A person reviews Georgia's most-fished species first, then coverage can be marked verified.
2. Tests on a physical iPhone, then TestFlight.
3. Signed rule packs from a small host, so closures and corrections do not wait for an app update.
4. A fish model with commercial rights and a published test on Georgia fish.
5. A second state, using the same format.
6. Widgets, optional sync and paid features, if the owner wants them.
