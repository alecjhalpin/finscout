# Fish identification model card

**No model ships.** The app says that automatic identification is not available and offers species search. The figures below come from a research test of models that FinScout does not contain.

## What the app requires of a model
- A `classifier-manifest.json` with its version, licence, training data source, label list and thresholds, and `approvedForProduction: true`.
- Every label linked to a species in the guide. Labels without one can never be a confident answer.
- A percentage is shown only if a calibration report is linked. Otherwise the app uses words.
- Look-alikes among the plausible answers keep the result open, however large the margin.
- The angler always confirms the species. The model's answer is stored separately and never enters a rule check by itself.

## Before one can be approved
Commercial rights to the weights and training data; a held-out test on photos of Georgia fish, by species, with confusion between look-alikes; tests on wet, bent, partly hidden and non-fish photos; calibration; speed and heat on the oldest supported iPhone.
- The photo is cropped to the fish before the model sees it. The current code uses a plain centre crop, which is not good enough. Apple's subject lifting is the first option to try, with a manual crop as the fallback. Neither is built or tested yet.

## Research test, 27 December 2026
1,586 openly licensed photos of 170 species, one per photographer per species, taken after the tested model's release. Names come from the iNaturalist community, not an expert.

| System | First guess right | Right within three |
|---|---|---|
| Fishial v0.10.2, Georgia species only, cropped to the fish | 61% (58-64) | 72% (70-75) |
| The same, whole photo | 36% (32-40) | 47% (43-51) |
| A small classifier trained on its features, cropped | 63% (60-66) | 76% (74-79) |

With a 0.60 cut-off, the small classifier answered 52% of fish photos and was right on 90% of those. Look-alikes were often wrong: black basses 52%, sturgeons 18% on only 11 photos. So results must always be a shortlist with look-alikes.

It cannot ship: Fishial states no licence for its weights, and the accuracy is too low. The proposed bar for switching identification on is at least 95% right when it answers, on 1,000 or more expert-checked catch photos, and at most 1% of non-fish photos given a fish name. The owner has not agreed to that bar yet.
