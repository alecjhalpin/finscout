# Fish identification: model evaluation and training plan

Tested 27 December 2026. Second round, with openly licensed models.

## Verdict

**No model is ready to ship yet, but there is now a clear winner to build on.** BioCLIP 2, combined with a small classifier of ours, names the right fish first in 71% of new photos and within three guesses in 85%. The best result before was 63% and 76%. It works on the whole photo, so it needs no separate fish detector.

It is good enough to be the starting point. It is not good enough to switch on, for four reasons:

1. **It is too big for a phone.** The image part has 304 million values, about 0.6 GB at half precision. It has to teach a smaller model first.
2. **It fails on the look-alikes that matter most.** It gets 36% of flounders, 36% of sturgeons and 49% of requiem sharks right.
3. **Too few test photos are from Georgia (55), and no expert has checked the names.**
4. **It was trained partly on images with non-commercial terms.** The model itself is MIT licensed, but a lawyer should confirm this is acceptable in a paid app.

The app should launch with manual lookup and show automatic identification as unavailable.

## Second round: openly licensed models

Same photos, same split and same classifier method as the first round. The number to beat was 62.7%. Brackets are 95% ranges, on 1,586 fish photos of 170 species.

| Model | Weights licence | Photo view | First guess right | Within three |
|---|---|---|---|---|
| DINOv2 small | Apache 2.0 | Cropped | 50.6% (48-53) | 67.2% (65-70) |
| DINOv2 base | Apache 2.0 | Cropped | 56.7% (54-59) | 75.2% (73-78) |
| Fishial features (first round) | Not stated | Cropped | 62.7% (60-66) | 76.1% (74-79) |
| BioCLIP 2, plain classifier | MIT | Cropped | 63.5% (61-66) | 79.8% (78-82) |
| BioCLIP 2, species names only, no training by us | MIT | Whole | 68.2% | 84.9% |
| **BioCLIP 2, classifier plus species names** | MIT | **Whole** | **70.9% (68-73)** | **85.4% (84-87)** |
| BioCLIP 2, classifier plus species names | MIT | Whole and cropped | 72.0% (70-74) | 87.2% (85-89) |

- On the plain like-for-like test BioCLIP 2 only ties with Fishial. The gain comes from using the whole photo and the model's own knowledge of species names.
- Adding the crop gains about one point, which is within the margin of error (-0.4 to 2.6). It also needs a fish detector, and the one used here is AGPL. The whole-photo version is the better choice.
- With the fish filling at least a tenth of the frame (1,267 photos), the whole-photo version gets 75% first and 89% within three.
- Georgia photos: 67% (51-81) on 55 photos, too few to rely on.
- For the 32 species with fewer than 10 training photos, it gets only 22%.

The classifier strength, the weight given to species names, the confidence scaling and the cut-offs were all chosen on training photos. The advantage of whole photos first showed up on the test photos, then held on the training photos too (71.0% against 67.9% in cross-checks), so treat it as well supported rather than fully independent. The test photos were taken after every model here was released, except for the "outside the catalogue" fish, which are older and may have been seen.

### Refusing to answer (whole-photo version)

| Cut-off | Fish photos answered | Right when it answers | Non-fish given a name | Fish outside the catalogue given a name |
|---|---|---|---|---|
| 0.48 | 77% | 84% | 0.3% | 24% |
| 0.72 | 56% | 93% | 0.3% | 10% |
| 0.88 | 41% | 97% (95-98) | 0% of 399 | 4.0% of 300 |

The gap between stated confidence and actual accuracy averages 1.9 points on catalogue fish. That is well calibrated, but it does not hold for fish outside the catalogue. A few answers were wrong at over 95% confidence, such as a sharksucker called a whale shark, Nile tilapia called a goldfish, and blue tilapia called Nile tilapia.

### Look-alikes (whole-photo version)

| Group | Photos | First guess right | Answered at 0.72 | Right when answered |
|---|---|---|---|---|
| Black basses | 66 | 68% | 35 | 86% |
| Sunfishes | 160 | 72% | 90 | 96% |
| Catfishes and bullheads | 102 | 67% | 42 | 90% |
| Pickerels and pikes | 52 | 48% | 17 | 76% |
| Gars | 56 | 61% | 19 | 79% |
| Temperate basses | 45 | 78% | 31 | 97% |
| Requiem sharks | 53 | 49% | 18 | 89% |
| Snappers | 24 | 75% | 14 | 100% |
| Stingrays | 22 | 77% | 15 | 100% |
| Kingfishes (whiting) | 20 | 50% | 4 | 75% |
| Red and black drum | 16 | 81% | 11 | 91% |
| Flounders | 14 | 36% | 6 | 33% |
| Seatrouts | 13 | 54% | 6 | 83% |
| Hammerheads | 11 | 45% | 5 | 100% |
| Sturgeons | 11 | 36% | 0 | - |
| King, Spanish and cero mackerel | 8 | 88% | 5 | 100% |

Groups with fewer than about 30 photos are only a hint. The most common mix-ups were summer and southern flounder, grass and common carp, redfin and chain pickerel, and Alabama and spotted bass.

**Never let a photo decide a rule** for flounders, sturgeons, sharks, gars, pickerels, black basses or any fish whose limit depends on telling it from a look-alike.

# First round: Fishial

The rest of this section records the first round. Its verdict is replaced by the one above.

## What was tested

The model is the Fishial.AI classifier v0.10.2, released 2 April 2026: a DINOv2 ViT-B/14 network with 866 fish labels, 169 of which match our 199 Georgia species.

| | |
|---|---|
| Fish test photos | 1,586 photos of 170 catalogue species, at most 20 per species and one per photographer per species |
| Reject test photos | 399 photos of other living things and 300 of fish outside the catalogue |
| Training photos for our head | 4,210 catalogue fish and 1,299 reject photos |
| Photo source | iNaturalist open data, CC0 and CC BY only, with community-confirmed names |
| Leak control | Fish test photos were taken after the model's release, so it cannot have trained on them. Their photographers do not appear in the catalogue training photos. |
| Cropping | A fish detector finds the fish first. That detector is AGPL and was used for this test only. |

## Results

Ranges in brackets are 95% intervals.

| System | First guess right | Right within three guesses |
|---|---|---|
| Fishial, all 866 labels, cropped | 54% (51-58) | 65% (62-68) |
| Fishial, limited to Georgia species, cropped | 61% (58-64) | 72% (70-75) |
| Fishial, limited to Georgia species, whole photo | 36% (32-40) | 47% (43-51) |
| Our head on Fishial features, cropped | 63% (60-66) | 76% (74-79) |
| Our head on Fishial features, whole photo | 38% (34-41) | 51% (48-55) |

The Fishial rows cover the 1,563 photos of species it knows. The head rows cover all 1,586.

- **Cropping matters most.** Without it, accuracy drops by about 25 points.
- **Clear photos do better, but not enough.** With one fish filling at least a tenth of the frame (1,123 photos), our head gets 67% first and 81% within three.
- **Saltwater is easier than fresh water**: 69% against 58%.
- **Georgia photos** are too few to rely on: 53 photos, 76% (64-88) for Fishial.

### Refusing to answer

Our head gives one probability for each photo. The cut-offs below were set on training photos, then applied to the test photos.

| Cut-off | Fish photos answered | Right when it answers | Non-fish given a name | Fish outside the catalogue given a name |
|---|---|---|---|---|
| 0.35 | 66% | 82% | 4.3% | 11.7% |
| 0.60 | 52% | 90% | 0.8% | 4.0% |
| 0.78 | 41% | 94% | 0% | 1.3% |

Its probabilities are close to honest, with an average gap of 4.5 points between stated confidence and actual accuracy. Fishial's own scores are off by 20 points and are worse at spotting non-fish, so they should not be shown to users as confidence.

### Look-alikes

Share of photos where the first guess was right:

| Group | Species | Photos | Fishial | Our head |
|---|---|---|---|---|
| Black basses | 8 | 66 | 44% | 52% |
| Sunfishes | 10 | 160 | 67% | 69% |
| Catfishes and bullheads | 8 | 102 | 47% | 49% |
| Pickerels and pikes | 4 | 52 | 38% | 50% |
| Gars | 3 | 56 | 41% | 43% |
| Temperate basses | 4 | 45 | 44% | 64% |
| Requiem sharks | 15 | 53 | 49% | 57% |
| Snappers | 3 | 24 | 58% | 75% |
| Stingrays | 3 | 22 | 91% | 82% |
| Kingfishes (whiting) | 3 | 20 | 70% | 60% |
| Red and black drum | 2 | 16 | 56% | 69% |
| Flounders | 3 | 14 | 64% | 57% |
| Seatrouts | 2 | 13 | 54% | 54% |
| Hammerheads | 4 | 11 | 55% | 45% |
| Sturgeons | 2 | 11 | 18% | 18% |
| King, Spanish and cero mackerel | 3 | 8 | 88% | 88% |

Groups with fewer than about 30 photos are only a hint. Some wrong answers were very confident, such as redspotted sunfish called spotted sunfish at 95%, and Alabama bass called spotted bass at 95%.

**Never let a photo decide a rule** for sturgeons, sharks, black basses or any fish whose limit depends on telling it from a look-alike. The app should show both species and ask the angler to check the clues.

### Limits of this test

- Names come from the iNaturalist community, not from an expert, so some labels are wrong.
- iNaturalist photos include dead, partial and underwater fish. Photos of a fresh catch may score differently.
- 62 of the 170 species had fewer than five test photos. Per-species figures for them mean very little.
- Fishial may have trained on some of our older training photos. That cannot raise the test scores directly, but it makes the training-photo estimates less certain.
- The "outside the catalogue" fish photos are older, so Fishial may have seen them.
- The model ran in reduced precision. On 126 crops its features matched full precision (similarity 0.9997 or better) and its top label agreed on 125.

## Licences

| Candidate | Weights licence | Training data | Can we ship it? | Size and Core ML |
|---|---|---|---|---|
| Fishial classifier v0.10.2 | Code is MIT. Nothing states a licence for the weights. | Not stated | **Not until Fishial confirms in writing** | 94.7M values. Converted here to a 173 MB package, not yet checked on a Mac |
| Fishial detector | Built on Ultralytics YOLO26, so AGPL-3.0 | Not stated | **No**, unless a paid Ultralytics licence is bought | 21.8M values |
| BioCLIP and BioCAP (ViT-B/16), not tested | MIT | TreeOfLife, which includes images with non-commercial terms | Probably, after a legal view on the training images | 150M values, about 0.6 GB. Large for a phone |
| **BioCLIP 2** (ViT-L/14) | MIT, confirmed on its model page | TreeOfLife-200M. Its page lists images under CC0 up to CC BY-NC-SA, and FathomNet images under CC BY-NC-ND | Probably, after a legal view on the training images | 428M values, 1.7 GB. Too large for a phone; useful to teach a smaller model |
| DINOv2 | Apache 2.0, confirmed on the model pages | Meta's own web image set | **Yes** | The small version is phone-sized. It knows no fish names, so it needs our head |
| DINOv3 | Custom Meta licence | Meta's own set | Yes, with "Built with DINOv3" shown and an indemnity | Not tested |
| Apple Create ML image classifier | Built into iOS | Only our photos | **Yes** | Very small, native Core ML |
| community-fish-detector, RF-DETR versions | Stated as Apache | Mixed licences | Probably, after checking the data terms | A Nano version exists |

For finding the fish on the phone, Apple's built-in subject lifting needs no extra licence. It has not been tested on fish photos.

Data sources: iNaturalist CC0 and CC BY photos are usable with credit. Most iNaturalist photos are non-commercial and were left out. FishBase is non-commercial and cannot be used in a paid app. ITIS names are public domain.

This is a reading of published terms, not legal advice.

## Training plan

**Replaced on 27 December 2026** by the [training readiness report](https://claude.ai/artifact/TZ9ariLhibHUbHTwcZiQhi), which uses Alec's own RTX 5060 and starts with DINOv2. The plan below is kept for reference.

**Data.** There are 46,993 openly licensed main photos for 190 of our species. 142 species have at least 30, and 48 have fewer. A useful model needs about 100 per species, plus at least 30 expert-checked catch photos per species kept aside for testing. The gaps are mostly sharks and rare basses. Georgia DNR and the app's own users, with consent, are the best sources for them.

| Step | What | Where | Cost |
|---|---|---|---|
| 1 | Compare openly licensed models | Done, see the second round above | $0 |
| 2 | Get a legal view on BioCLIP 2's training images | A lawyer | To be quoted |
| 3 | Use BioCLIP 2 to teach a phone-sized model (DINOv2 small, 22M values) on about 47,000 open photos, then test it on these same photos | One rented RTX 4090 at $0.89 an hour | About $20 to $50 for several runs |
| 4 | Convert it to Core ML and time it on real iPhones | GitHub's Mac runners and a phone | $0 to about $10 |
| 5 | Collect catch photos and have a biologist check the names | Georgia DNR, app users with consent, a fisheries biologist | To be quoted |

If the legal view is no, the fallback is to fine-tune DINOv2 on the same photos. It starts from a lower score, so expect it to need more data.

The step 3 and 4 totals are estimates from published prices, not quotes. Nothing has been bought.

**Suggested bar before switching it on**, for Alec to agree:

- At least 95% right when it answers, on at least 1,000 expert-checked catch photos, half or more from Georgia and nearby states.
- At most 1% of non-fish photos given a fish name.
- No species offered as an answer with fewer than 30 test photos.
- Always shown as a suggestion with look-alikes, never as proof of what a rule allows.

## Sources

[Fishial code](https://github.com/fishial/fish-identification), [BioCLIP 2](https://huggingface.co/imageomics/bioclip-2), [TreeOfLife-200M](https://huggingface.co/datasets/imageomics/TreeOfLife-200M), [DINOv2 base](https://huggingface.co/timm/vit_base_patch14_dinov2.lvd142m), [BioCLIP models](https://imageomics.org/bioclip-ecosystem/pages/models.html), [Ultralytics licence](https://www.ultralytics.com/blog/yolo-license-edge-devices-mobile-apps), [community-fish-detector](https://github.com/WildHackers/community-fish-detector), [DINOv3 licence](https://ai.meta.com/resources/models-and-libraries/dinov3-license/), [iNaturalist open data](https://github.com/inaturalist/inaturalist-open-data), [RunPod prices](https://www.runpod.io/pricing), [GitHub runner prices](https://docs.github.com/en/billing/reference/actions-runner-pricing).

Second round figures: `model/round2_metrics.json` and `model/round2_predictions.csv`. First round figures: `model/metrics.json`, `model/per_species.csv`, `model/lookalike_groups.csv`. Photos used: `model/evaluation_photos.csv`.
