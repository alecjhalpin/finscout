# Test report

Every push to `main` runs these checks on GitHub's standard hosted machines. Results are in the [Actions tab](https://github.com/alecjhalpin/finscout/actions).

## What runs
| Check | Command | Where |
|---|---|---|
| Logic tests | `swift test --package-path Packages/FinScoutKit` | Linux |
| Data check | `swift run --package-path Packages/FinScoutKit packcheck "$PWD/data"` | By hand, before data is committed |
| Live weather, tide and river services | `swift run --package-path Packages/FinScoutKit livecheck "$PWD/FinScout/Data/stations-us-ga.json"` | Linux |
| Release build | `xcodebuild build -configuration Release` for `generic/platform=iOS`, unsigned | Mac, Xcode 27 |
| Screen tests, small phone | `scripts/ci_simulator.sh small` | iPhone 17e simulator, UTC |
| Screen tests, large phone | `scripts/ci_simulator.sh large`, split over two machines as `large tours` and `large flows` | iPhone 18 Pro Max simulator, Georgia time |

## Full run: 27 December 2026, commit 28f1e02, [run 52088157124](https://github.com/alecjhalpin/finscout/actions/runs/52088157124)
| Check | Result |
|---|---|
| Logic tests | 121 passed, 0 failed |
| Release build | Succeeded |
| Live weather, tide and river services | Passed |
| Small phone | 3 of 3 screen tests passed |
| Large phone | 11 of 11 demo screen tests passed |
| Real app with live Georgia DNR data | 2 of 2 passed. Explore listed 323 places with the default filter |

The screen tests cover all five tabs in light, dark and large text; a catch from photo to a failed rule check; an unknown fish saved by hand; editing, deleting and restoring a catch, and the bag and journal counts that follow; closed and unverified places; place search; and the loading, offline, saved-copy and camera-off states.

The street-level count asked Apple about 65 of the 323 listed places, evenly spread. It had pictures near 12 of them. Nobody checked that the pictures show the right place.

## Found by these tests and fixed
- On a new install, a header photo larger than its frame took the taps meant for the Profile button.
- With large text or the keyboard open, the map card's height fed back into the layout and the app stopped responding.
- A refresh of the forecast could be canceled by the redraw it caused.
- A search that matched only unverified places said "No places match". It now offers to show them.

## Not tested
- **Any physical iPhone**: camera, light, zoom, focus, GPS, haptics, notifications, heat, battery and sunlight readability.
- **iOS 18 to 26.** The app is built to run from iOS 18, but only the current simulators were used.
- VoiceOver by a person, and Increase Contrast on screen. The color ratios were calculated.
- On screen: centering on a real location, map clusters, the full-screen street view, choosing a photo from the library, trips, and export. Clusters, trips and export have logic tests.
- Photo length estimates against real fish.
- Whether the Georgia rules are right. No person has compared them with the official text, so the app gives no positive answer for a real catch.
- Upgrade from an older version, because there is none yet.

## Screens
All of these use the demo mode, which has invented places, rules and catches. The species guide shows the real guide.

| | | | |
|---|---|---|---|
| ![Explore](screenshots/explore.jpg) | ![Forecast](screenshots/forecast.jpg) | ![Look-alikes](screenshots/identify.jpg) | ![Rule check](screenshots/rule-check.jpg) |
| ![Journal](screenshots/journal.jpg) | ![Species](screenshots/species.jpg) | ![Dark mode](screenshots/forecast-dark.jpg) | ![Large text](screenshots/large-text.jpg) |

The full set is on the [ci-screenshots branch](https://github.com/alecjhalpin/finscout/tree/ci-screenshots), replaced on every run.
