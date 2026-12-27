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

## Baseline: 27 December 2026, commit b828630, [run 52058574214](https://github.com/alecjhalpin/finscout/actions/runs/52058574214)
| Check | Result |
|---|---|
| Logic tests | 112 passed, 0 failed |
| Release build | Succeeded |
| Small phone | 3 of 3 screen tests passed |
| Large phone | 7 of 7 demo screen tests passed |
| Real app with live Georgia DNR data | Passed. Explore listed 269 places with the default filter |

The live check of federal services was added after this run.

The screen tests open all five tabs in light, dark and large text; take a photo through look-alikes, species choice, rule check, a length that is too short, and saving; save an unknown fish by hand; open the forecast with no connection; and open rule coverage and the species guide.

## Found by looking at the first screenshots, and fixed
- The verdict did not say which rule failed. It now names the rule.
- The catch time used the phone's time zone, not that of the state where the fish was caught.
- Icons ran into text at large sizes, and search in the species guide was hidden behind a small icon.

## Not tested
- **Any physical iPhone**: camera, light, zoom, GPS, notifications, heat, battery and sunlight readability.
- **iOS 18 to 26.** The app is built to run from iOS 18, but only the current simulators were used.
- VoiceOver by a person. Labels exist, but nobody has listened to a full session.
- Every filter, export, edit and delete path on screen. Their logic has tests; the buttons do not.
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
