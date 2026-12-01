# BUILD handover (1 December 2026)

A summary of work done in a cloud Claude Code session, so the next session can pick up from here.

## Where things stand

| Item | Status |
|---|---|
| Web app (this repo) | **v0.13.0**, merged to `main` (commit `440ea6b`) and published by Vercel |
| Live URL | `https://build-nu-sage.vercel.app` (Vercel project **build**, Production tracks `main`) |
| Garmin sync | Built and tested with mocked responses. **Not yet confirmed against the real Garmin API.** |
| Vercel env vars | Owner added `GARMIN_PERSONAL_API_KEY` and `BUILD_SYNC_CODE` under Production |
| SwiftUI iPhone app | **Missing from the phone.** Source isn't in this repo. It may be in `~/Downloads/macbackup` on the new Mac. |
| New Mac | Xcode not installed yet |

## What changed in v0.13.0

1. **Strava removed, Garmin added.**
   - Sync uses Garmin's Connect Personal API (self-serve personal keys launched October 2026).
   - The key lives only in the server env var `GARMIN_PERSONAL_API_KEY`. The browser never sees it.
   - `lib/garmin.cjs`: POSTs to `https://personal.connectapi.garmin.com/personalapitoken-service/personal-api/personal-api-key/token` with `Authorization: ApiKey <key>`. The response body is a JWT bearer token that lasts 24 hours. The token is cached and refreshed once on a 401.
   - Activities come from `/activitylist-service/activities/search/activities?start&limit&startDate&endDate`, 100 per page, up to 10 pages.
   - Fields read: `activityId`, `activityName`, `activityType.typeKey` (anything containing "running"), `startTimeLocal`, `distance` (metres), `movingDuration` or `duration`, `averageHR`. These follow Garmin's official Python client ([garmin/connect-personal-api-python](https://github.com/garmin/connect-personal-api-python)) and the usual Garmin Connect format. **They have not been checked against a live response.**
   - `api/garmin/activities.js` is the serverless route. Optional `BUILD_SYNC_CODE` env var: when set, the route requires `Authorization: Bearer <code>`, and the app asks for the code once per device.
   - `api/health.js` reports `garminConfigured` and `syncCodeRequired`.
   - `garmin-client.js` handles browser sync: on open, on return to the app, and from a **Sync now** button. It updates changed Garmin runs in place, keeping the same id, so saved reviews survive.
   - All Strava OAuth routes, cookies, `lib/strava.cjs` and `strava-client.js` are deleted. The old Strava env vars in Vercel (`STRAVA_CLIENT_ID`, `STRAVA_CLIENT_SECRET`, `BUILD_SESSION_SECRET`) are unused and can be deleted.
   - Runs already saved with `source:'strava-api'` still count for automatic matching (`isSynced()` in `app.js`).
2. **Simpler app.** The plan generator and manual plan builder are removed (`plan-generator*.js`, `plan-builder-client.js`), as is the unused `analysis-client.js`. Onboarding is now: goal → import plan (or explore the example) → view build.
3. **Garmin CSV import.** `data.js` accepts Garmin `Activities.csv` (Title and Time columns, fractional seconds, trail, treadmill and track runs).
4. **Dev server fix.** It now serves `setup.js`, `race-catalog.js` and `race-picker-client.js`.
5. README rewritten for the current app. Tests: 42 Node tests (including `tests/garmin.test.cjs`), and the Playwright mobile walkthrough passes.

## Next steps

1. **Confirm the live sync.** Open `build-nu-sage.vercel.app/api/health` and expect `"version":"0.13.0","garminConfigured":true`. Then open the app, go to **Activity**, enter the sync code and tap **Sync now**. If the error is "Garmin rejected the personal API key", check the key in Vercel. If runs arrive with wrong or missing numbers, compare a real activity-search response with the field names above and adjust `normalise()` in `lib/garmin.cjs`.
2. **Bring back the iPhone app.**
   1. Install Xcode from the App Store.
   2. In Xcode, go to **Settings → Accounts** and add your Apple ID.
   3. Find the `.xcodeproj` (look in `~/Downloads/macbackup`) and open it.
   4. Connect the iPhone, tap **Trust**, and turn on **Settings → Privacy & Security → Developer Mode**.
   5. In **Signing & Capabilities**, tick **Automatically manage signing** and choose your Team. Change the Bundle Identifier if it clashes.
   6. Pick the iPhone as the destination and press **Run**.
   7. On the phone, go to **Settings → General → VPN & Device Management** and trust the developer.

   With a free Apple ID, apps installed from Xcode stop working after 7 days. The paid Apple Developer Program extends that to a year and adds TestFlight.
3. **Update the iPhone app** so it matches the web app's Garmin sync and simpler onboarding. If it wraps the web app, it may only need to point at `build-nu-sage.vercel.app`.
4. **Clean up Vercel.** Optionally delete the three old Strava env vars.

## Open questions and known gaps

- The original handover asked for work on `BUILD-Source-v7.zip` (v0.17.0-preview). That zip was never shared, so this work is based on the GitHub repo at v0.12.1. If v0.17 holds newer work, it needs merging with these changes.
- Physical-iPhone and live-Garmin checks have not been done.

## Also in this session

- **IronLog** (a separate single-file gym tracker) is published as a private Claude artifact at `https://claude.ai/artifact/LkpULwnTG8K8JVAejMXFfo`. It saves workouts privately to the owner's claude.ai account, and CSV export works. To install it, open the link in Safari and use **Add to Home Screen**. It comes with about 9 weeks of sample workouts; clear them with **Log → Select → Delete**.
