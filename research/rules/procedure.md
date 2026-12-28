# Review, refresh, suspension and rollback

This is a proposal. Times and roles need the owner's agreement. No official source sets them.

## Roles
| Role | Who | May do |
|---|---|---|
| Drafter | Software or an AI | Draft rows, compare hashes, propose changes. **Never** sets `humanReviewed`, `reviewer` or `lastReviewedAt`. |
| Reviewer | A named person who knows the state's fishing law | Compares each row with its source and accepts or rejects it. |
| Publisher | Owner, or someone the owner names | Signs and releases a pack. Should not be the only reviewer. |
| Anyone | | May trigger a suspension. |

## 1. Review
1. Freeze the draft: give the pack a version, and save the original source files and their SHA-256 in private storage.
2. For each row the reviewer opens the source and checks: species, water, dates, number, unit, measuring method, whether a limit is a daily or possession limit, exceptions, and the section number.
3. Check boundaries on purpose: exactly at the minimum, just under it, the first and last day of a season, and the day a rule changes.
4. Record the result for every row: accepted, corrected or rejected, with the reviewer's name, date and source hash. A correction goes back to step 2.
5. Resolve conflicts with a written answer from the agency. Never pick the more likely source. Until it is resolved the row stays pending.
6. Coverage becomes `verified` only for the exact waters, species, dates and rule types reviewed, with every applicable rule type either present or stated by the source not to exist.

## 2. Publish
1. Run `scripts/validate_pack.py`. It refuses verified coverage, published rule sets and reviewer names, because it is for drafts. A release version of the check must confirm the review record instead.
2. Run the app's rule tests against the pack.
3. The publisher signs the pack. The app checks the signature and hash before use and keeps its current pack if either fails.
4. Keep the release, its sources' hashes and the review record together. Never edit a released version; make a new one.

## 3. Refresh
| Source | How often | If it is missed |
|---|---|---|
| Closure pages and press releases | Daily | After 3 days the app shows closures as not checked and stops giving a positive answer. |
| Coastal rule text, agency limits page | Weekly | `stale` after `refreshBy`. |
| Inland rule text, guide, refuges and parks | Every 30 days | `stale` after `refreshBy`. |
| State code | Every 90 days, and after each legislative session | `stale` after `refreshBy`. |
| Links for the other 49 states and federal and tribal bodies | Every 30 days | Link shown as not recently checked. |
| Board of Natural Resources agendas | Monthly, https://gadnr.org/dnr-board-meeting-agenda-and-items | Early warning only. |

1. Run `scripts/refresh.py stale` and `scripts/refresh.py fetch`.
2. `SAME`: record the check date. It extends freshness but is not a review.
3. `CHANGED`: treat the affected rows as `stale` at once, draft the change, and send it to the reviewer. A layout change also counts until a person has looked.
4. `FAILED`, `REFUSED` or `UNCHECKED`: not the same as unchanged. A person opens the page. Do not work around a site's refusal.
5. A rule with a known future date is added early with `effectiveStart`, and the old one gets `effectiveEnd`. Recheck the official text on the day.

## 4. Suspend
Suspend the smallest affected scope: species, water and rule type. Suspend first and investigate after.

Triggers:
- An emergency closure or rule change that the pack does not include.
- A credible report that a released rule is wrong.
- Two official sources disagree on a released rule.
- A source disappears, or its `refreshBy` date has passed and nobody can check it.
- A signature or hash does not match.

Steps:
1. Set the rule set or coverage row to `suspended`, add a notice with the official link, and release a new signed version. Target: within 4 hours of a confirmed closure.
2. The app answers "Cannot verify" for that scope and shows the official link.
3. Phones that are offline cannot receive a suspension. The closure freshness limit is what protects them.
4. Lift it only after a reviewer accepts the corrected rows.

## 5. Roll back
1. Use it for a bad release, not for a change in the law.
2. Pick the last good version. Check that none of its rules has expired and that no closure came after it. If either is true, suspend that scope instead.
3. Release its content under a **new, higher** version number, so the app accepts it and the history stays in order.
4. Run the validator and rule tests again. Record why, who and when.
5. Answers saved in a user's journal keep the pack version they were made with. Mark those made with a withdrawn version.

## 6. Audit log
One line for each action, never edited: time, person or tool, action, pack version, rule or scope IDs, source ID and hash, reason. Keep it with the releases.

## Practice before launch
Rehearse one suspension and one rollback with a synthetic pack, and time them.
