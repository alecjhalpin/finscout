# Notes for the app thread

The contract shapes fit. Points to handle:

1. **Two access files.** `access-us-ga.json` (66 points) may go in the public repository. `private/access-us-ga.full.json` (839 points) may not: Georgia DNR's layer states no licence. Don't commit the private file, `access-id-registry.json` or `access-build-report.json`; all three contain DNR-derived names. Both access files have the same shape, so you can develop against the private one locally. **In the shipped app, load DNR's places live: see `dnr-live/README.md`.**
2. **Only 9 public-file points are `verified`** (325 in the private file). The rest are `access: "unknown"` and must stay out of "verified public" results (MAP-01).
3. **`verified` does not mean open.** Check `operation`. A closure overrides DNR's own layer: the layer calls the Ogeechee US 1 ramp open, but the closures page says it is closed.
4. **`operation: "open"`** appears only on DNR-run sites, and only as of `lastCheckedAt`. Show the date and link <https://georgiawildlife.com/closures>.
5. **State-wide caution** (posted 10/28/26, no place for it in the contract): low water may leave DNR ramps shallow or with a drop-off at the end.
6. **`waterClasses` can be empty** for rivers in coastal counties, where the source doesn't say fresh or tidal. Treat it as unknown, not as neither.
7. **`kinds: ["other"]`** means the agency calls it a "boating site" without saying ramp or carry-in.
8. **`wheelchairAccessible` is always `unknown`.** DNR lists accessible parking, restrooms or docks separately; those facts are in `notes`.
9. **`coordinateQuality` is `approximate`** throughout. Don't present directions as leading to a confirmed entrance (MAP-02).
10. **`targetTaxonIDs`** come from DNR's species flags, matched to ITIS. "SeaTrout", "Flounder", Altamaha bass and Bartram's bass are left out because they don't map to one ITIS species.
11. **Samples:** use `samples/` (live). `samples-from-packages/` is superseded; if you publish any of it, keep its `NOTICE.md`.

## Parser traps
- CO-OPS: numbers are strings; times have no zone; units depend on the request (the samples use `english`: °F, knots, feet); `currents_predictions` mixes strings and numbers.
- NWS: forecast `windSpeed` is text such as "10 mph"; observation values are objects with a `unitCode` and a nullable `value`; alert `geometry` can be null.
- USGS: `value` is a string; temperature is °C; "latest" can be years old; responses have `numberReturned` but no `numberMatched`.
