# Notes on contract version 1

## How we read the contract (please confirm)
- Empty `taxa` (no taxon IDs and no groups) means **every fish**. Used for "release all fish" and place-wide rules.
- Empty `waterClasses` means every water in the jurisdiction. Georgia's saltwater table and creel rule apply by species, not by water, so most rows leave it empty.
- Georgia's "daily creel limit" is both a daily and a possession limit. Each is written as two `count` rows.
- "1 per person or boat, whichever is fewer" is two rows, one per person and one per vessel. Both must pass.
- `taxonGroups[]` carries an extra `notes` key. `waterbodies[].bounds` and `spatialRef` are omitted because we have no boundary data.
- Where the source gives a range that may not be taken, such as 15 to 22 inches, exactly 15 and 22 are treated as not allowed until a reviewer decides.
- `closureCheck.freshForDays` is 3. That is our proposal, not an official figure.
- `coverage-national.json` has no `timeZone` values, because some states have several and we did not look them up.

## Behaviour the app needs
- **No coverage row or group match means unknown, never "no rule".** `ga-other-sharks` is an open group: the law covers every shark not named elsewhere.
- **An `unparsed` row in scope must block a positive answer.** Shared border waters and public fishing areas rely on this.
- **Two rows of the same type can disagree with no override.** Bluefish season and gag length do. Show the conflict.
- **Red drum must be evaluated on the catch date**, because its limits change on 2027-01-01.
- `overrides` is used only for striped, white and hybrid bass, where the rule says "Notwithstanding".

## What could not be expressed
| Rule | What we did |
|---|---|
| Delayed harvest: trout must be released November 1 to May 14, but fishing is allowed | `season` with `closed` dates. The app must word this as "closed to keeping", not "closed to fishing". A yearly recurring `retentionProhibited` would be better. |
| Dolphin on certified headboats: 10 per paying passenger instead of 54 per boat | Boat limit carries a condition. |
| Limits posted on a sign that replace the written rule | `unparsed` row on every public fishing area. |
| Open group: "all other sharks" | Group note and coverage gap. |
| Closed unless a federal quota is available (shortfin mako) | `unparsed`. |
| "Last Saturday in March" | `unparsed`. |
| Sunrise and sunset hours | `unparsed`. |
| Limits in quarts, pints or bushels; peeler stage; width from spike to spike | `unparsed` for blue crab. Shrimp, oysters and clams are directory-only. |
| Rules on a method rather than a species (spearfishing, minnow traps) | `unparsed`. |
| Tributaries and "downstream of" stretches | `areaDescription`, so the answer is unknown. |
| Hybrids other than striped x white bass | No taxon ID. Recorded in group notes. |

## IDs added
`finscout-micropterus-pucpuggy` (Bartram's bass), `finscout-micropterus-calliurus` (Altamaha bass) and `finscout-morone-chrysops-x-saxatilis` (hybrid striped bass) have no ITIS record. The two bass names were checked against the University of Georgia announcement of 2025-09-19. All other IDs were looked up in ITIS on 2026-12-27.
