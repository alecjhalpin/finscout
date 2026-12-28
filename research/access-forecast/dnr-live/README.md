# Loading Georgia DNR's places live

Alec chose on 27 December 2026 to load DNR's places from its public map service, with no copy in the public repository. DNR states no licence or terms for this, so some risk remains. The coordinator advised a legal check before the App Store launch.

**May be committed:** everything in this folder. The rules are ours and the fixture is invented.
**Must not be committed:** DNR responses, `private/`, `access-id-registry.json`, `access-build-report.json`. That includes test recordings, screenshots of raw data and CI artifacts. Tests must use `response.synthetic.json`.

| File | Use |
|---|---|
| `rules.json` | Bundle in the app: request, field mapping, status rules, closures |
| `response.synthetic.json` | 13 invented rows in DNR's response shape |
| `expected.synthetic.json` | What the app must produce from them |

## Request
GET `queryURL` from `rules.json`. No key. It asks for the whole state at once, so **the user's location is never sent**. Don't add a location filter.

Checked live on 27 December: 893 rows, 1.1 MB before compression, one page.
- If `exceededTransferLimit` is true, repeat with `resultOffset` raised by the rows received.
- Send a generic User-Agent.
- **Errors arrive with HTTP 200** and an `error` object. Check for it before reading `features`.
- Geometry is `x` = longitude, `y` = latitude, WGS 84.

## Mapping
`fields` maps contract names to DNR columns. Flags are `Y`, `N`, `U` in either case; anything else, blank or null, is `unknown`. Conditions (`if`, `publicIf`, `openIf`, `seasonalIf`) are `{column: regex}`: case-insensitive search, all must match, and a leading `!` on the column means it must **not** match.

Apply in this order:
1. Drop a row with no geometry, outside `bounds`, matching any `dropIf`, or with no name.
2. `kinds`: every `kindFlags` column that is `Y`. Drop the row if there are none.
3. `access`: `restricted` if `MoreInfo` matches `restrictedText`; else `public` if any `publicIf` matches; else `unknown`.
4. `verification`: `verified` only when `access` is `public`; otherwise `pendingReview`.
5. `operation`: `closed` if `Status` contains "clos"; `open` if it is "Open" and `openIf` matches; else `unknown`. If not closed and `seasonalIf` matches, `seasonal`.
6. First matching `waterClassIf`, else an empty list. First matching `permitIf`, else `unknown`. Then every matching `factsIf`.
7. `officialURL`: `Link1` only if it is https and its host matches `officialHosts`; else `source.officialURL`. DNR also links to blogs and shops.
8. `managingAgency` through `agencyNames` (null means not stated). `targetTaxonIDs` from `taxonFlags`. `notes` from the `notes` list.
9. Closures, last. Match each item's regex against "Name Waterbody", and its county against `County`. Set `operation` and add the note with the closures link. **This overrides DNR's layer**, which still lists the closed Ogeechee US 1 ramp as open.

`id` is `ga-dnr-` plus `GlobalID_2`, so saved spots survive a refresh. `coordinateQuality` is `approximate`. `lastCheckedAt` is the time of the last successful response, including a 304. Every amenity not mapped is `unknown`.

## How long "open" can be trusted
The app can't tell whether DNR posted a closure after `closures.comparedAt`.
- Show `open` only while `comparedAt` is under `closures.openValidDays` (8) days old. After that show `unknown`. Keep `closed` until a newer rules file removes it.
- Always show the date and the link to DNR's closures page.
- Never show "no closures".

The limit is our proposal, not a DNR rule: one week between checks plus a day of slack. The weekly check is `scripts/check_closures.py`. It must compare `closures.json` with the page and ship a new `rules.json` to keep "open" showing. Hosting `rules.json` where the app can refresh it would avoid an App Store update each time.

## Caching
- Fetch when the user first opens Explore, not at launch, and never in the background.
- Refetch at most once every 24 hours, or on pull-to-refresh at most once every 10 minutes. DNR last edited the layer on 3 December, so daily is plenty.
- Send the saved `ETag` as `If-None-Match`. The service answers 304 with no body when nothing changed (tested).
- Keep the last good response on the device, in Caches, excluded from backup. DNR's cache header allows only 30 seconds, so this longer copy is our choice, made for offline use and to spare their server.
- After 30 days without a successful check, stop showing the cached points as verified and label them out of date.

## Failure
| Case | Do |
|---|---|
| Offline, timeout (20 s), 5xx, or an `error` body | Keep the last good copy with its date. With none, show the bundled federal places and "Georgia DNR places can't be loaded right now", with the DNR map link and Retry |
| 429 | Obey `Retry-After`; otherwise wait an hour |
| Other failures | One retry after 5 s, then wait for the user |
| A `requiredFields` column is missing, or under `minimumPlausibleRows` rows | Reject the whole response, keep the last good copy, log it without location data |
| The service is withdrawn, or DNR objects | Turn the source off. Include a switch in the remotely refreshed rules, if you host them |

Never show an empty map as "no access nearby" when the load failed.

## Joining with the bundled places
`access-us-ga.json` has federal places that DNR also lists. For a live point and a bundled point that share a kind and are within 25 m, or within 75 m with nearly the same name, show one pin. Keep the bundled `id`. A closure or restriction from either wins. `verified` from the bundled managing agency wins over DNR's `unknown`; DNR's `unknown` never downgrades it.

## Credit
Show "Access data: Georgia DNR, Wildlife Resources Division", with the retrieval date. Don't imply DNR endorses the app.

## Expected live result on 27 December 2026
893 rows received, 73 dropped, 820 kept: 265 public and verified, 7 restricted, 548 unknown. Counts will drift as DNR edits the layer. Use them as a sanity check, not a test.
