# FinScout regulations data

Checked on 2026-12-27. **Nothing here has been checked by a person.** Every rule is a draft and every source is `pendingReview` or `unreviewed`, so the app must keep answering "Cannot verify".

| File | What it is |
|---|---|
| `rulepack-us-ga.json` | 239 draft rules for Georgia inland and coastal waters, with the source and section for each. Contract version 1. |
| `source-registry.json`, `.csv` | All 106 sources: 31 for Georgia and nearby federal rules, 75 link-only pages elsewhere. |
| `coverage-matrix.csv` | Georgia in detail, plus the other 49 states and federal and tribal bodies as directory-only links. |
| `coverage-national.json` | The directory-only part in the app's format. |
| `conflicts-and-gaps.md` | Where official sources disagree, and what is missing. |
| `second-region.md` | Recommendation for the second coastal region. |
| `corrections-2026-12-27.csv` | Every change made when the draft was compared with the originals. |
| `procedure.md` | Review, refresh, suspension and rollback. |
| `CONTRACT_NOTES.md` | What the app's format could not express. |
| `scripts/` | Validator and refresh helper. Standard library only. |

## What needs Alec

1. **A named reviewer** who knows Georgia fishing law and will compare each rule with its source. Without one, no rule can be shown as verified. A Georgia DNR fisheries biologist or game warden would be ideal. Coastal Resources Division: (912) 264-7218.
2. **Questions for Georgia DNR**, listed in `conflicts-and-gaps.md`. The two that change an answer today are the bluefish season and the gag minimum size.
3. **Reuse permission.** The rule pack holds facts, section numbers and links, and no copied passages. Publishing quoted text, tables or images would need permission from the Georgia Secretary of State (its site carries a Fastcase copyright notice), Georgia DNR or eRegulations. Whether the facts alone need any permission is a question for a lawyer.
4. **Agreement to the second region** (Texas is recommended).

## Time-sensitive

- **2027-01-01:** red drum goes from 5 fish of 14 to 23 inches to 3 fish of 15 to 24 inches. Both versions are in the pack with their dates. The new text was not yet on the Secretary of State site.
- **2027-01-01:** a Reef and Migratory Fish Endorsement is required for nine species or groups.
- **2026-12-31:** the special red snapper season in federal waters ends.

## Compared with the originals on 2026-12-27

An AI did this comparison. It is not the human review the app needs, so every rule is still a draft.

- **Saved and hashed:** the Georgia rule pages, the official Department 391 PDF, the agency, guide and closure pages, both Board memos, the NOAA and park pages, and the two federal code sections (from govinfo.gov). Copies are in `/mnt/project-files/finscout/private/rule-sources`. Keep them out of the public repository.
- **Saltwater table:** a script compared 107 season, limit and size rows with the table in Rule 391-2-4-.04. All agree after the shark corrections.
- **Other rows:** read against the source text. Changes are in `corrections-2026-12-27.csv`.
- **Board memos:** the marked pages were read by eye. They agree with the 2027 red drum and endorsement rows.
- **Garbled text:** the official PDF completes Rule .15(1). Item (d) of Rule .03(3) is missing from the PDF too.

### Still open
1. **Red drum:** on or after 2027-01-01, confirm the new row (3)(m) on the Secretary of State site. Until then it rests on the press release and the Board memo.
2. **State code (O.C.G.A. 27-4-1, -5, -10 and -11.1):** not compared. FindLaw and Justia refuse automated access. A person must open them. Five things rest on them: the 50-fish total, the two pole-and-line rows, the posted-limits row and the fresh and salt water boundary notes.
3. **NOAA shark, tuna and billfish page:** it only links to other pages, which were not read. Whether shortfin mako is open today is still unknown.

### Commands
```
python3 scripts/validate_pack.py rulepack-us-ga.json coverage-national.json
python3 scripts/refresh.py stale --pack rulepack-us-ga.json
python3 scripts/refresh.py fetch --registry source-registry.json --store /mnt/project-files/finscout/private/rule-sources --only ga-
```
Use `--only fed-` for the federal sources. `refresh.py` has now run against the real sites, and a second run reported no false changes. State agency hosts outside Georgia are not on the network allow-list, so their links report as unchecked.
