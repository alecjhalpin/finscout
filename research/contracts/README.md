# FinScout data contracts, version 1

Owner: the "Build the native iOS app" thread. These shapes are what the app decodes. If your sources need something this cannot express, say so in a `CONTRACT_NOTES.md` in your own folder and use the `unparsed` escape hatch. Never bend a rule to fit.

## Conventions for every file
- UTF-8 JSON, camelCase keys, one top-level object with `schemaVersion: 1`, a `version` string and `dataClass`: `"production"` (from real sources) or `"synthetic"` (invented; never shown as real).
- Omit a key, or use `null`, when a fact is not known. Never write a guess, an empty string or 0 for "unknown". Three-state facts use `"yes" | "no" | "unknown"`.
- Exact numbers that take part in a legal comparison are **strings** (`"15.5"`), in the unit the source uses.
- Calendar dates `"2026-12-27"`. Yearly recurring dates `"--03-15"`. Timestamps ISO 8601 UTC without fractions (`"2026-12-27T03:00:00Z"`).
- **Taxon IDs are `itis-<TSN>`** (for example `itis-168160`), always the currently accepted TSN. If ITIS has no record, use `finscout-<genus>-<species>`. All threads use the same IDs. Do not type a TSN from memory; look it up.
- Jurisdiction IDs: `us-ga` (state), `us-fed-<slug>` (federal), `us-tribal-<slug>`, `us-refuge-<slug>`, `us-park-<slug>`. Waterbody IDs: `us-ga-<slug>`.
- The app's repository is **public**. Every photo, dataset and model must be redistributable and carry its licence. If it is not, deliver it in a separate `private/` folder and say so.

## Source (used by all packs)
```json
{"id":"ga-dnr-regs-2026","jurisdictionID":"us-ga","authority":"Georgia DNR, Wildlife Resources Division",
 "officialURL":"https://…","title":"…","section":"p. 12","revision":"2026 edition",
 "effectiveStart":"2026-01-01","effectiveEnd":"2026-12-31","publishedDate":null,
 "retrievedAt":"2026-12-27T03:00:00Z","lastReviewedAt":null,"reviewer":null,
 "refreshBy":"2027-01-31","updateIntervalDays":30,"ingestionMethod":"manual transcription",
 "rights":"…","contentHash":"sha256:…","reviewStatus":"pendingReview","notes":"…"}
```
`reviewStatus`: `unreviewed | pendingReview | humanReviewed | rejected`. **An AI may never write `humanReviewed`, `reviewer` or `lastReviewedAt`.** Those come from a named person comparing against the source. Until then the app shows the rule for reference and answers "Cannot verify".

## Rule pack: deliver to `rules/rulepack-us-ga.json`
See `examples/rulepack.synthetic.json`.
- `jurisdictions[]`: `id, name, type (state|federal|tribal|refuge|park|interstate), authority, parentIDs[], timeZone (IANA), officialURL`
- `waterbodies[]`: `id, name, aliases[], jurisdictionIDs[], kind (lake|river|stream|estuary|coastal|offshore|pond|other), waterClasses[] (freshwater|saltwater|tidal), coManaged (bool), boundaryNotes, bounds {minLat,minLon,maxLat,maxLon}, spatialRef {dataset,version,featureID}`
- `taxonGroups[]`: `id, name, taxonIDs[], sourceID` (for "black bass" and similar; the legal definition, not a biological guess)
- `sources[]`: as above
- `ruleSets[]`: `id, version, name, jurisdictionID, status (draft|published|suspended), effectiveStart, effectiveEnd, sourceIDs[], rules[]`
- `coverage[]`: `id, jurisdictionID, waterScope, taxa, ruleTypes[], status (directoryOnly|pendingReview|partial|verified|stale|suspended), effectiveStart, effectiveEnd, sourceIDs[], gaps[], notes`. "Complete" means every rule type that could apply was looked for, and either a rule row exists or the source says there is none.
- `notices[]`: urgent closures. `id, title, jurisdictionID, waterScope, taxa, kind (closure|ruleChange|advisory), state (active|lifted|unknown), effectiveStart, effectiveEnd, sourceID, checkedAt`
- `closureCheck`: `{checkedAt, sourceIDs[], freshForDays}`: when the closure pages were last looked at.

### Rule
`id, type, taxa {taxonIDs[], groupIDs[]}, waterScope {waterbodyIDs[], excludedWaterbodyIDs[], waterClasses[], areaDescription}, effectiveStart, effectiveEnd, conditions[], value, overrides[], overrideBasis, originalText, locator, sourceID, notes`
- Empty `waterbodyIDs` means the whole jurisdiction, narrowed by `waterClasses`. `areaDescription` is for an area no waterbody ID can express ("below the dam to the bridge"); the app then treats applicability as unknown.
- `overrides`: IDs of rules this one legally replaces where both apply, and `overrideBasis`: where the source says so. **No stated precedence means no override**; the app reports the conflict.
- `conditions[]`: `{"kind":"mode|gear|residency|permit|age|other","value":"…","question":"yes/no question shown to the angler"}`. The rule applies only when all are answered yes.
- `originalText`: a short verbatim excerpt, only where permitted.

| `type` | `value` |
|---|---|
| `retentionProhibited` | `{"reason":"…"}` |
| `season` | `{"open":[{"start":"--03-15","end":"--05-15"}]}` (inclusive days, may wrap a year end), or `"closed":[…]` |
| `length` | `{"unit":"in","method":"total","permitted":[{"min":"12","minInclusive":true}]}`. `permitted` is a **union** of ranges that may be kept. A protected slot is two ranges: below it and above it. Bounds: `min,minInclusive,max,maxInclusive` |
| `weight` | `{"unit":"lb","permitted":[…]}` |
| `count` | `{"max":10,"period":"daily","per":"person","sizeRange":null}`. `period`: `daily|possession|trip`; `per`: `person|vessel|party`. The limit is shared by everything in `taxa`. For "no more than 2 over 22 inches" put `{"unit":"in","method":"total","range":{"min":"22","minInclusive":false}}` in `sizeRange` |
| `requirement` | `{"kind":"permit|licence|gear|reporting|other","question":"yes/no question; yes means satisfied"}` |
| `unparsed` | `{"summary":"…"}`: a rule you found but cannot represent. Always evaluates to unknown |

`method`: `total | fork | standard | lowerJawFork | carapace | unspecified`. Use `unspecified` if the source does not define it, and quote what it does say. `unit`: `in | cm | mm | ft | lb | oz | kg | g`.

## Species: deliver to `fish-id/species.json`
`{schemaVersion, version, dataClass, sources[], taxa[]}`; taxon:
`id, scientificName, itisTSN, inatTaxonID, commonNames[] (preferred first), aliases[], synonyms[], family, familyCommonName, waterClasses[], idClues[], lookAlikes[{taxonID, distinguishing}], typicalLength {minInches,maxInches,note}, habitat, range, handlingNotes, statuses[{jurisdictionID, status (native|introduced|invasive|protected), sourceID}], images[], sourceIDs[]`
Image: `file (relative path), caption, creator, licence (SPDX or CC name), licenceURL, sourceURL, modifications, isPrimary`. JPEG, long edge at most 1200 px. Real photographs or licensed illustrations of a correctly identified specimen.
Include every taxon the Georgia rules mention, and protected or commonly confused look-alikes.

## Classifier: deliver to `fish-id/model/manifest.json` beside the model
`{schemaVersion, modelID, version, file, sha256, format (coreml|onnx|tflite), inputWidth, inputHeight, preprocessing, labels[{index, name, taxonID, isReject}], calibration {status (calibrated|uncalibrated), method, temperature, reportURL}, thresholds {accept, minimumMargin, reject}, licence, provenance, geographicScope, approvedForProduction}`
`approvedForProduction` stays false until there is a holdout evaluation. Without an approved model the app says identification is unavailable. If only a conversion on a Mac is missing, deliver the conversion script; our CI has macOS.

## Access points: deliver to `access-forecast/access-us-ga.json`
`{schemaVersion, version, dataClass, sources[], points[]}`; point:
`id, sourceID, sourceFeatureID, mergedFrom[{sourceID, sourceFeatureID}], name, kinds[] (boatRamp|carryInLaunch|pier|bank|dock|other), waterClasses[], waterbodyName, waterbodyID, latitude, longitude, coordinateQuality (entrance|facility|approximate|centroid), access (public|restricted|unknown), operation (open|closed|seasonal|unknown), managingAgency, county, state, amenities {parking,restrooms,wheelchairAccessible,lighting,fishCleaning} (each yes|no|unknown), fee (yes|no|unknown), feeDescription, permitRequired (yes|no|unknown), permitDescription, hours, targetTaxonIDs[], officialURL, lastCheckedAt, refreshBy, verification (verified|pendingReview|unverified), notes`
`verified` for access means: the managing agency's own data says it is a public fishing or boating access. It does not need a human review, but `lastCheckedAt` must be real.

## Forecast: deliver to `access-forecast/`
- `stations-us-ga.json`: `{schemaVersion, version, dataClass, sources[], stations[{id, provider (usgs|noaaTides|ndbc), name, latitude, longitude, waterbodyName, waterClasses[], parameters[] (waterTemperature|flow|gageHeight|tidePrediction|waterLevel|wind), officialURL}]}`
- `providers.md`: for NWS, USGS, NOAA CO-OPS and WeatherKit: current endpoints, terms, attribution text, limits, retirement dates.
- `samples/<provider>/<name>.json`: unedited real responses, which become parser test fixtures.
