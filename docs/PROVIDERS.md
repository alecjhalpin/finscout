# Providers and cost

No provider needs a key, so there is nothing to configure. If one is added, put its key in `Config/Local.xcconfig`, which git ignores, and prefer a small server over shipping a key in the app.

| Provider | Use | Terms | Cost |
|---|---|---|---|
| National Weather Service API | Hourly forecast, observations, warnings | Public domain; asks for a User-Agent | Free |
| NOAA CO-OPS | Tides, coastal temperature and level | Public domain; credit shown | Free |
| USGS Water Data API v1 | River flow, level, temperature | Public domain; credit shown | Free |
| Georgia DNR map service | Access places | **No licence stated. Legal check before launch** | Free |
| Google Maps link | Opens a public place in Google Maps when tapped. A plain link, no SDK, key or copied content | Google Maps URLs terms | Free |
| Apple MapKit | Map, search, directions, Look Around and satellite pictures of public places | Apple Developer Program terms | Included |
| GitHub raw file | Access closures file | GitHub terms. Not meant as a high-traffic host; move it before a large launch | Free |

**Running cost today:** none. **Expected before launch:** Apple Developer Program, 99 USD a year; a domain and simple web hosting for the support and privacy pages; a paid Georgia rules reviewer and a legal check, for which no quotes exist yet.

## Attribution
Fish pictures: CC0, CC BY 4.0, CC BY 2.0, CC BY-SA 2.0 or public domain, credited one by one in the app and in `data/species.json`. State outlines: US Census Bureau through us-atlas (ISC licence). The app has no third-party code. App icon and scenery are original drawings in this repository.
