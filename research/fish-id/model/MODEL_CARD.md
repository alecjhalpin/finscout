# Model cards

**Status: no model is approved and no model file is shipped.** `manifest.json` has no file and `approvedForProduction` is false. The app must show automatic identification as unavailable.

# Preferred starting point: BioCLIP 2 with a small classifier (research, second round)

- **What it is:** the BioCLIP 2 image model (ViT-L/14) with a linear classifier of 184 fish and one "not a supported fish" class, combined with the model's own match to each species name.
- **Trained on:** the classifier used 4,210 catalogue fish photos and 1,299 reject photos from iNaturalist, CC0 and CC BY only. BioCLIP 2 itself was trained by its authors on TreeOfLife-200M.
- **Intended use:** research, and teaching a phone-sized model. At about 0.6 GB it is too large to ship.
- **Not for:** deciding legal size or bag limits, telling protected fish from look-alikes, or food safety.
- **Measured on 1,586 newer photos by other photographers, using the whole photo:** 71% right first time (95% interval 68-73), 85% within three. At a cut-off of 0.72 it answers 56% of fish photos and is right on 93% of those. It names 0.3% of non-fish photos and 10% of fish outside the catalogue.
- **Weakest groups:** flounders, sturgeons, hammerheads, pikes, requiem sharks and kingfishes.
- **Calibration:** temperature scaled. The average gap between confidence and accuracy is 1.9 points on catalogue fish. It does not hold for fish outside the catalogue.
- **Licence:** the weights are MIT. Some of its training images carry non-commercial terms, so get a legal view before using it for a paid app.
- **Known limits:** community-confirmed labels, few photos for many species, and only 55 Georgia test photos. Expert review has not happened.

# First round: research head on Fishial features (0.1.0-research)

**Status: replaced as the preferred route, and not approved. No model file is shipped.** `manifest.json` has no file and `approvedForProduction` is false.

- **What it is:** a linear classifier with 184 fish and one "not a supported fish" class, trained on 768-number features from the Fishial v0.10.2 classifier.
- **Trained on:** 4,210 catalogue fish photos and 1,299 reject photos from iNaturalist, CC0 and CC BY only.
- **Intended use:** research, and as the baseline to beat.
- **Not for:** deciding legal size or bag limits, telling protected fish from look-alikes, or food safety.
- **Measured on 1,586 newer photos by other photographers:** 63% right first time (95% interval 60-66), 76% within three. At a cut-off of 0.60 it answers 52% of fish photos and is right on 90% of those, and it names 0.8% of non-fish photos.
- **Weakest groups:** sturgeons, gars, hammerheads, catfishes, pikes and black basses.
- **Calibration:** temperature 1.05. Average gap between confidence and accuracy is 4.5 points.
- **Licence:** the base weights have no stated licence, so this cannot be distributed until Fishial confirms in writing.
- **Known limits:** community-confirmed labels, few photos for 62 species, and little Georgia data. Expert review has not happened.

Full method and tables: `../MODEL_EVALUATION.md`.
