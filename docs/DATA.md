# Data: coverage, format, review and rollback

## Coverage today
| Data | Coverage | State |
|---|---|---|
| Rules | Georgia fresh and salt water, 239 rows, 51 named waters | Drafted by software from official pages. **None reviewed by a person.** |
| Rule links | 50 states and 8 federal pages | Found by search. Not all opened and checked |
| Species | 204 fish of Georgia, 197 with pictures, 200 with sourced clues | Drafted by software from cited sources. Pictures are openly licensed or public domain. Most were named by community members, and no expert has checked them |
| Access, bundled | 66 federal places in Georgia, 9 confirmed public | US government work |
| Access, coast | 47 piers and shore spots, 3 confirmed public | Georgia DNR, Coastal Resources Division. No license stated by DNR. The owner chose to include it on 27 December 2026 |
| Access, live | Georgia DNR map service, about 820 places | Loaded by the app. No licence stated by DNR |
| Stations | 433 tide and river stations in and near Georgia | US government work |

The source of every row is inside its file, under `sources`: authority, link, section, date read, hash and review state.

## Rule format
`Packages/FinScoutKit/Sources/FinScoutCore/Rules/RulePack.swift` is the schema. A rule has a type (retention, season, length, weight, count, requirement, unparsed), the species or groups and waters it covers, effective dates, conditions, an exact value, the original text and a source. Things the format cannot express are `unparsed` and always block a positive answer. Invented examples are in `FinScoutFixtures`, separate from `data/`.

## Review
1. Print a review sheet: `swift run --package-path Packages/FinScoutKit packcheck review "$PWD/data/rulepack-us-ga.json"`.
2. A person who knows Georgia fishing law opens each source and checks species, water, dates, number, unit, measuring method, daily or possession limit, exceptions and section.
3. They test the edges on purpose: exactly at the minimum, just under it, and the first and last day of a season.
4. Conflicts between official sources are settled with a written answer from the agency. The row stays pending until then.
5. The reviewer's name, the date and the source hash are recorded. Only then may a source become `humanReviewed`, a rule set `published` and coverage `verified`. Software may never set these.

## Refresh
| Source | How often | If missed |
|---|---|---|
| Closure pages for rules | Daily | After 3 days the app gives no positive answer |
| Access closures (`remote/access-updates-us-ga.json`) | Weekly | After 8 days "open" becomes unknown |
| Coastal rules | Weekly | Out of date after `refreshBy` |
| Inland rules, refuges, parks | 30 days | Out of date after `refreshBy` |

If a source changed, its rows count as out of date until a person has looked. A page that could not be opened does not count as unchanged.

## Suspend and roll back
- Suspend the smallest scope: set the rule set to `suspended`, and add a notice with the official link. The app then answers "Cannot verify".
- To roll back, release the last good content under a new, higher version. First check that nothing in it expired and that no closure came later.
- Today a rule change needs an app update. Signed remote packs should come before any verified coverage is released.
