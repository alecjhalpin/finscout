# FinScout

A native iPhone app for recreational anglers: public fishing access, conditions, official fishing rules, photo-based species help and a private catch journal. Working title, not yet cleared as a trademark.

**Status:** in development, not on the App Store. See [docs/STATUS.md](docs/STATUS.md) for what works and what does not.

> FinScout is an aid, not legal advice. It says "Cannot verify" whenever a rule, place, species or measurement is not certain. No Georgia rule in this repository has been reviewed by a person yet, so the app gives no positive answer for any real catch.

## Run it
You need a Mac with Xcode 27 or later. There are no third-party packages and no API keys.

```sh
git clone https://github.com/alecjhalpin/finscout && cd finscout
open FinScout.xcodeproj     # choose the FinScout scheme and an iPhone simulator, then Run
```

**Demo mode.** Add the launch argument `-demo` (Product > Scheme > Edit Scheme > Run > Arguments). It uses invented species, rules and places under a red banner, and is compiled only into Debug builds. `-empty`, `-offline`, `-showIntro` and `-dark` change what it shows.

**On your iPhone.** Copy `Config/Local.xcconfig.example` to `Config/Local.xcconfig` and enter your Apple team ID and a bundle identifier you own. That file is ignored by git. A free Apple account is enough to run on your own phone for seven days at a time.

**Without a photo model.** No fish model ships yet. Search for the species by name, or save the catch without one. Everything else works.

## Test it
```sh
swift test --package-path Packages/FinScoutKit                          # rules, data, forecast, journal. Runs on Mac or Linux.
swift run --package-path Packages/FinScoutKit packcheck "$PWD/data"     # validates the data files
scripts/ci_simulator.sh large                                              # app build, UI tests and screenshots (Mac)
```

## Where things are
| Path | What |
|---|---|
| `FinScout/` | The app: `App`, `Design`, `Services`, `Features`, bundled `Data` |
| `Packages/FinScoutKit/` | All logic without a user interface, with its tests |
| `data/` | Source of truth for bundled data. Run `scripts/build_data.py` after a change |
| `remote/` | The small closures file the app refreshes between releases |
| `scripts/make_project.py` | Generates `FinScout.xcodeproj`. New Swift files are picked up without it |
| `docs/` | Decisions, status, data, privacy, App Store material |
| `ml/fish-id-training/` | Scripts and photo list that train the fish identification model on a Windows PC |
| `research/` | Source research, model tests, scenery originals and screenshots behind the app. See its README for what is left out |

## Limits to know
- Rules: Georgia only, drafted by software, awaiting human review. Other states have links to the agency.
- Lengths estimated from a photo are never used in a rule check.
- The activity rating is an experimental rule of thumb.
- Links in the state directory have not all been opened and checked.
