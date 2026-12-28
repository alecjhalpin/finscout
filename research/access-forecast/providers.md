# Forecast data providers

Checked 27 December 2026 from official documentation and live requests. The responses are in `samples/`.

## Recommendation

| Need | Use | Why |
|---|---|---|
| Weather, hourly forecast, observations | **National Weather Service (NWS)** | Free, no key, public domain, and results may be stored with a catch |
| Warnings and advisories | **NWS** | It is the issuing authority |
| Tides, coastal water level and temperature | **NOAA CO-OPS** | Free, no key, public domain, official predictions |
| River flow, gauge height, river water temperature | **USGS Water Data API v1** | Official observations. The older service shuts down 22 Feb 2027 |
| Offshore buoys | **NDBC**, later | Free text files; add after the first three work |
| Fallback weather | **WeatherKit**, not at launch | See its terms below |
| Sunrise, sunset, moon phase | Calculate on the phone | Works offline; test against published tables |

WeatherKit is not the main source for four reasons. Its data may be cached only temporarily and may not feed a derived database, so weather could not be saved in the journal. It needs a paid membership and an entitlement. An app using it may not be designed or marketed for emergency or life-saving purposes. Its alert text may not be altered. NWS has none of these limits, though it covers only the US.

## Comparison

| | NWS | CO-OPS | USGS v1 | WeatherKit |
|---|---|---|---|---|
| Cost | Free | None stated | Free | 500,000 calls a month with Apple Developer Program membership; 1 million is $49.99 a month |
| Key | None; a User-Agent is required. A key is planned, no date | None | Optional | Entitlement (app) or signed token (REST) |
| Limit | Not published; clears in about 5 seconds | Throttled, no number published | Docs say "a few queries per hour" without a key; not enforced in our light use (see below). 1,000 an hour with one | Monthly quota |
| Storing results | Allowed | Allowed | Allowed | Temporary, for performance only |
| Uptime promise | None | None | None | None |

## NWS: `https://api.weather.gov`
- `/points/{lat},{lon}` returns the URLs to use next: `forecast`, `forecastHourly`, `forecastGridData`, `observationStations`, plus `forecastZone`, `county` and `timeZone`. Cache it, but re-check it from time to time: grid numbers and offices can change.
- `/gridpoints/{office}/{x},{y}/forecast` (12-hour periods, 7 days) and `/forecast/hourly`.
- `/stations/{id}/observations/latest`. Can lag 20 minutes, and values can be null. Seven days are kept.
- `/alerts/active?area=GA`, or `?zone=` with a zone ID. Alerts can have null geometry, so match on `affectedZones`, not on shape alone.
- **Coastal water:** marine forecasts come only from `forecastGridData`. Georgia zones are AMZ354 (Savannah to Altamaha Sound, to 20 NM), AMZ374 (the same, 20 to 60 NM), AMZ450 (Altamaha Sound to Flagler Beach, to 20 NM) and AMZ470 (20 to 60 NM). `/zones/forecast/AMZ354/forecast` does not work: it returned 404 "Zone Does Not Exist". `/alerts/active?zone=AMZ354` does work.
- **Terms:** public domain. Don't claim it as yours, imply endorsement, or alter it and present it as official. The NWS logo is protected. Wait a minute between retries during an outage.
- **Credit:** "Source: National Weather Service", with the issue time.

Sources: [API guide](https://www.weather.gov/documentation/services-web-api) · [disclaimer](https://www.weather.gov/disclaimer) · [marine zones](https://www.weather.gov/marine/atlantictext)

## NOAA CO-OPS: `https://api.tidesandcurrents.noaa.gov`
- Data: `/api/prod/datagetter?station=8670870&product=predictions&interval=hilo&datum=MLLW&units=english&time_zone=gmt&date=today&format=json&application=FinScout`
- Other products: `water_level` (needs `datum`), `water_temperature`, `wind`, `air_temperature`, `currents_predictions`.
- Stations: `/mdapi/prod/webapi/stations.json?type=tidepredictions` or `type=waterlevels`.
- One request can span a month of 6-minute data, or a year of high and low tides.
- Times carry **no time zone**: they are in whatever `time_zone` you asked for. Always ask for `gmt`.
- Values are strings. A predictions response has no station block, so keep the station ID from your request.
- Live responses say `no-store`, so the system URL cache won't keep them. The app must save them itself.
- Errors arrive as an `error` body. An unknown station returned HTTP 400. "No data was found" also arrives as an `error` body, so check the body whatever the status.
- **Terms:** public domain unless marked otherwise. Recent readings are preliminary (`q` is `p`), so say so. Predictions exclude weather effects such as storm surge.
- **Credit (requested):** "Tide data: NOAA/NOS/CO-OPS".

Sources: [data API](https://api.tidesandcurrents.noaa.gov/api/prod/) · [station API](https://api.tidesandcurrents.noaa.gov/mdapi/prod/) · [response fields](https://api.tidesandcurrents.noaa.gov/api/prod/responseHelp.html) · [terms](https://tidesandcurrents.noaa.gov/disclaimers.html)

## USGS: `https://api.waterdata.usgs.gov/ogcapi/v1/collections`
**Do not build on `waterservices.usgs.gov`.** The published schedule slows it by 10 seconds a request from 11 January 2027 and closes it on 22 February 2027.

- Newest reading: `/latest-continuous/items?f=json&monitoring_location_id=USGS-…&parameter_code=00060`
- History: `/continuous/items`, at most three years a request. Station details: `/monitoring-locations/items`.
- Parameters: `00010` water temperature (°C), `00060` flow (ft³/s), `00065` gauge height (ft).
- `value` is a string and can be null. Show `approval_status`: "Provisional" readings can change.
- "Latest" can be years old: of Georgia's series, 26 of 126 temperature and 61 of 363 flow readings date from before 2026. Check `time`.
- Few river gauges measure temperature (96 current ones in Georgia). If one doesn't, show "not measured here"; never estimate it.
- **Limits:** a 429 means stop. Keyless responses carried **no** `X-RateLimit` headers, so the app cannot read its remaining allowance. About 20 keyless requests in 8 minutes from one address all succeeded. The real ceiling is unknown, because finding it would mean exhausting it. Plan for the documented "few queries per hour".
- **Key:** a key shipped inside an app can be extracted, so launch without one: one request per gauge the user opens, cached 15 minutes. If the limit proves too tight, a small cache server holding the key is the fix, and that would need Alec's approval.
- **Credit:** "U.S. Geological Survey".

Sources: [API docs](https://api.waterdata.usgs.gov/docs/ogcapi/) · [keys](https://api.waterdata.usgs.gov/docs/ogcapi/keys/) · [migration](https://api.waterdata.usgs.gov/docs/ogcapi/migration/) · [shutdown schedule](https://waterdata.usgs.gov/blog/wdfn-waterservices-degradation/) · [credits](https://www.usgs.gov/information-policies-and-instructions/copyrights-and-credits)

The 1,000-an-hour figure was measured by the authors of the USGS `dataretrieval` package (its ADR 0010), not published as a promise.

## WeatherKit
- On iOS use the Swift framework (iOS 16 or later) with the WeatherKit capability on the app ID.
- Gives current conditions, a 10-day hourly forecast and, in some regions, next-hour rain and alerts.
- Terms, from Attachment 8 of the Program License Agreement (file dated 29 October 2026):
  - 1.2: no charge for access to the data in its original form. This matters if forecasts are ever a Pro feature.
  - 1.3: not for emergency or life-saving purposes.
  - 1.4: follow the attribution rules, and never alter or obscure alerts.
  - 1.5 and 1.6: no bulk feeds or derived databases; only temporary, limited caching.
  - 2.2: the end-user licence must carry a set weather warning.
- **Credit:** the Apple Weather mark and the legal link to its data sources.

Sources: [overview and prices](https://developer.apple.com/weatherkit/) · [licence, Attachment 8](https://developer.apple.com/support/downloads/terms/apple-developer-program/Apple-Developer-Program-License-Agreement-English-UK.pdf) · [data sources](https://developer.apple.com/weatherkit/data-source-attribution/)

## Others
- **NDBC buoys:** `https://www.ndbc.noaa.gov/data/realtime2/{station}.txt`, last 45 days, mostly hourly and ready by 25 past. NDBC asks for minimal requests. Column units still need checking. [Guide](https://www.ndbc.noaa.gov/faq/rt_data_access.shtml)
- **NWS river stages (NWPS):** `https://api.water.noaa.gov/nwps/v1/docs/` has flood categories and river forecasts. Its key, limits and terms are not stated, so treat it as a later addition. [Overview](https://water.noaa.gov/about/api)

## Caching and outages
These are proposed app settings, not provider rules. Use the provider's cache headers where they allow storing and are longer.

| Data | Refresh after | Mark stale after | When the provider is down |
|---|---|---|---|
| Alerts | 5 min while on screen | 15 min | "Can't check alerts now", with the last check time. **Never "no alerts"** |
| Current observation | 15 min | 2 hours | Last reading with its time, then unavailable |
| Hourly forecast | 1 hour | 6 hours | Last forecast with its issue time; hide hours already past |
| Grid lookup | 7 days | 30 days | Use the saved one |
| Tide predictions | 30 days | 1 year | Saved predictions work offline |
| River and tide readings | 15 min | 3 hours | Last reading with its time |

- An alert ends at its `ends` time, or `expires` if that is missing. Drop it then, even offline.
- An empty alert list means "no active alerts" only after a successful response.
- Keep failure states separate: unavailable, empty, stale and error (test FC-01).
- Any bite score must be labelled experimental and kept apart from measurements (FC-02).
- These calls send the chosen location to the provider. Round it to two decimals (about a kilometre), and say so in the privacy policy.
