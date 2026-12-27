# Architecture and decisions

```
SwiftUI features ──> AppModel (one observable state) ──> FinScoutCore (pure logic, no UI)
                         │                                  Rules · Places · Species · Forecast · Access · Journal · Packs
                         └─> Services: camera, location, photos, Core ML, notifications
```
`FinScoutCore` imports only Foundation, so its tests run on Linux in seconds. The app target holds everything that needs iOS.

## Decisions
1. **Rules are data, evaluation is code.** The evaluator is a pure function of the catch, the rule pack and the time. Each constraint is met, not met, unknown or not applicable. "Meets checked requirements" needs reviewed and current sources, complete coverage, fresh closure checks and every constraint met. A model never decides legality.
2. **Synthetic data cannot reach a real answer.** Packs carry a data class. The production evaluator refuses synthetic packs. Demo mode is compiled only into Debug builds.
3. **Exact decimals.** Legal numbers are text in the data and `Decimal` in code. Units keep the law's own unit.
4. **The journal is one JSON file, not SwiftData.** It is written atomically with the previous version kept beside it, has explicit migrations, and is tested on Linux, including damaged and newer files. A few thousand catches is well within reach. Move to a database if journals grow far beyond that.
5. **No account and no backend.** Nothing in the current features needs one. The app talks directly to public government services.
6. **NWS, not WeatherKit, is the weather source.** It is free, covers the US and has no terms against keeping a forecast with a catch.
7. **Each provider loads by itself.** Every part shows loaded, old, failed, not available or loading. A failure never hides another provider or looks like "nothing there".
8. **Georgia DNR places are read live.** DNR states no licence for its map layer, so its data is not in this repository or the app bundle. The app keeps a copy only in its cache. Federal places are bundled as a fallback.
9. **The remote closures file is narrow.** It can close places and switch the DNR source off. It cannot change the address asked or make a place public. Bad files are ignored.
10. **Bundled data is hashed.** The app checks each file against `data-manifest.json` and disables only the part that fails. This catches damage, not an attacker. Remote rule packs need signatures first; that is not built.
11. **The Xcode project is generated** by a short script with synchronized folders, so it does not conflict in reviews.
12. **Camera length is an estimate.** The app measures from a photo with a ruler in it. LiDAR and AR measuring were left out: they need testing on physical devices with real fish, and could not be used for legal sizes anyway.
