# Fish identification model card

**No model ships.** The app says that automatic identification is not available and offers species search. No accuracy figure exists, and none is claimed.

## What the app requires of a model
- A `classifier-manifest.json` with its version, licence, training data source, label list and thresholds, and `approvedForProduction: true`.
- Every label linked to a species in the guide. Labels without one can never be a confident answer.
- A percentage is shown only if a calibration report is linked. Otherwise the app uses words.
- Look-alikes among the plausible answers keep the result open, however large the margin.
- The angler always confirms the species. The model's answer is stored separately and never enters a rule check by itself.

## Before one can be approved
Commercial rights to the weights and training data; a held-out test on photos of Georgia fish, by species, with confusion between look-alikes; tests on wet, bent, partly hidden and non-fish photos; calibration; speed and heat on the oldest supported iPhone.
