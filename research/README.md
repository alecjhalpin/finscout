# Research and source material

The working files behind FinScout, copied from the project's shared folder on 27 December 2026. The app does not read anything here: it uses `data/`.

| Path | What it is |
|---|---|
| `access-forecast/` | Fishing places, stations and forecast providers: builders, tests, recorded government responses, coverage notes |
| `rules/` | Georgia rule research: source registry, coverage, conflicts, corrections, review procedure |
| `fish-id/` | Species catalog builders, model tests and results, training photo credits |
| `scenery/` | Full-size public domain scenery, with credits in `scenery.json` |
| `contracts/` | The data formats agreed between the parts of the project |
| `app/screenshots/`, `screenshots/` | Pictures of the app in demo mode at each stage. Places, rules and catches in them are invented |

The training scripts and the training photo list are in [`ml/fish-id-training/`](../ml/fish-id-training/).

## Left out of this public repository
Some documents here mention files that are not in it.

| Not here | Why |
|---|---|
| Any `private/` folder | Georgia DNR places with no stated license, saved copies of official pages, and model features whose license is unconfirmed |
| `access-build-report.json`, `access-id-registry.json`, `closures-page/` | Working files that carry Georgia DNR's records or page text |
| `lat`, `lon`, `date`, `uuid` and `login` columns of `evaluation_photos.csv`, and the real iNaturalist user numbers in its `observer` column | They tie photographers to exact places and days. `observer` is now a made-up group number, which keeps each photographer's pictures together. The numbers sort the same way as before, so `fuse.py`, `report.py` and `compare_backbone.py` get the same groups. `evaluate.py`, `fit_eval.py` and the training list builder need the full file |
| Dates, user numbers, record IDs, sizes and the Georgia flag in `picks.csv`, and the names on the 28 pictures that were not used | `make_picks.py` needs only the name, license and photo number |
| User numbers for CC0 photos in `training/photo_credits.csv` | CC0 asks for no credit. CC BY photos keep theirs |
| `fish-id/images/` | The same 464 pictures are in `data/species-images/` |
| `fish-id/training-kit.zip`, `app/finscout.bundle` | Second copies of files and history already in this repository |
| The training photos | Too large. `ml/fish-id-training/download.py` fetches them from the list |

Each picture keeps the license given in `fish-id/species.json`, `fish-id/scripts/data/extra_images.json` or `scenery/scenery.json`.
