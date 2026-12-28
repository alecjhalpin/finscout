# Fish identification and species catalogue

State on 27 December 2026. Nothing here has been checked by a fisheries expert.

## What is here

| Path | What it is |
|---|---|
| `species.json` | 204 Georgia taxa (version 2026.12.27-5): 200 with sourced clues, 197 with pictures. All marked `pendingReview` |
| `images/` | 464 pictures. Most are CC0 or CC BY 4.0. The 11 newest are public domain, CC BY 2.0, CC BY 4.0 or CC BY-SA 2.0; two are drawings. Credit for each is in `species.json` |
| `MODEL_EVALUATION.md` | Test results, licence table and training plan |
| `model/` | Manifest (not approved), model card, metrics for both rounds (`round2_*` is the newest) and the list of test photos |
| `scripts/` | Everything needed to rebuild or continue. `scripts/data/` holds the inputs |
| `private/` | **Do not publish.** Features and a head made with weights whose licence is not confirmed |

CC BY photos need the creator, licence link and the "modifications" note shown in the app. The project folder adds a provenance tag to each JPEG on saving; it does not change the picture. That tag says a file came through an AI tool. The photos are real photographs.

## Done on 27 December 2026 with network access

1. **Open models tested.** BioCLIP 2 is the best, at 71% first guess and 85% within three on whole photos. See `MODEL_EVALUATION.md`.
2. **Photos.** 10 of the 12 fish now have a picture. Spotted Bullhead and Bigeye Sixgill Shark still have none. No open photo of Spotted Bullhead was found. Museum photos of Bigeye Sixgill exist under CC BY on `images.ala.org.au` and `specify.saiab.ac.za`, which the cloud environment does not allow yet.
3. **Clues.** 17 of the 18 fish now have sourced clues. Striped Jumprock has none, because the sources found disagree about its stripes. The Notchlip Redhorse clues, and the lip shape of the Robust Redhorse, were read through a search summary, so check them first.
4. **ITIS.** All 201 numbers exist and are valid. Five fish are filed under an older name, which the catalogue already notes. *Micropterus calliurus* and *M. pucpuggy* still have no record.
5. **Georgia protected list.** The list dated 10 August 2026 is a proposal and is not in force. The state expects to seek approval in 2027. In force for our fish: Shortnose Sturgeon and Robust Redhorse (endangered), Spotted Bullhead and Suwannee Bass (rare). This was read from the marked-up rule in the state's own board papers, because the official rules site refused automated access. Check it again when the state votes.

To repeat the model test, set up as follows and run from `work/`:

```
mkdir -p work && cd work
cp -r <this folder>/scripts . && mkdir -p cat inat out emb2 && cp scripts/data/* cat/ && mv cat/fish_taxa.tsv inat/
pip install torch timm open_clip_torch scikit-learn scipy pandas pillow opencv-python-headless requests
python scripts/dl.py medium cat/evaluation_photos.csv img      # 7,794 of 7,800 were still available
python scripts/embed_fast.py open_clip:hf-hub:imageomics/bioclip-2 224 emb2/bioclip2.npz        # about 19 minutes on 4 cores
python scripts/embed_trainwhole.py open_clip:hf-hub:imageomics/bioclip-2 224 emb2/bioclip2_trw.npz  # about 10 minutes
python scripts/zeroshot.py && python scripts/fuse.py && python scripts/report.py crop whole both
```

`fit_eval.py NAME emb2/FILE.npz` scores a single set of features the way the first round did.

## Steps that need a Mac or a person

- `scripts/convert_coreml.py` converts the Fishial classifier. It ran here on Linux and produced a 173 MB package. The results have not been compared with the original, which needs macOS (`--check photo.jpg`). Do not ship the output.
- Written confirmation from Fishial of the licence for the weights and training photos.
- A fisheries biologist to review the species text, photos and look-alikes.

## Rebuilding

`python scripts/build_catalog.py out/species.json` and `python scripts/make_picks.py out`, both from `work/`. The 11 newest pictures come from `extra_images.py`, whose originals are in `scripts/data/extra_originals/` (copy its `extra` and `cand` folders into `work/`); `data/extra_images.json` holds their credits. `make_picks.py` needs the chosen photos first: `python scripts/dl.py large cat/picks.csv picks`. `evaluate.py` repeats the Fishial test and needs `private/emb` copied to `emb`, `private/labels.json` copied to `fishial/labels.json`, and `cat/evaluation_photos.csv` copied to `inat/sets.csv`.
