# Privacy and security checklist

| Item | State |
|---|---|
| No account, ads, analytics or tracking | Done |
| Photos re-encoded on import, which removes GPS and other metadata | Done |
| Photo identification on the device only | Done by design; no model yet |
| Position asked for only when a feature needs it, never in the background | Done |
| Forecast position rounded to 0.01 degree before it is sent | Done, tested |
| Access request covers the whole state and has no position | Done, tested |
| Exact catch position kept only if chosen. Export and catch card leave it out | Done, tested for export |
| Export and delete all data in the app | Done |
| HTTPS only; provider links followed only to the provider's own host | Done, tested |
| Spreadsheet formula injection blocked in the CSV export | Done, tested |
| Bundled data hash check | Done, tested |
| No secrets in the repository. The app uses no keys | Done |
| Signed remote rule packs | Not built. Required before remote rules |
| Outside privacy and legal review | Owner |

## Who receives what
NWS: rounded position. NOAA and USGS: station ID. Georgia DNR and GitHub: a fixed request. Apple Maps: searches, the map area, and the position of a public place whose picture is shown. Google Maps: only when the angler taps "Open in Google Maps", and only that public place's position, never a catch. All see the phone's internet address.
