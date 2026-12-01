# BUILD v0.13.0

BUILD is a phone-first companion for a marathon plan you already follow. Import the plan, sync your runs from Garmin, and record whether each session delivered the training it was meant to.

## What changed in 0.13.0

- **Garmin replaces Strava.** BUILD now syncs runs with your own [Garmin Connect Personal API key](https://developer.garmin.com/gc-developer-program/personal/personal-api). There is no OAuth flow, no Connect or Disconnect button, and no session secret.
- **Less to learn.** The plan generator and the manual session builder are gone, because plan writing is outside BUILD's job. Onboarding is now three choices: set your goal, import your plan (or explore the example), then view your build.
- **Garmin CSV exports import directly.** The activity importer reads Garmin's `Activities.csv`, including the Title and Time columns and treadmill, trail and track runs.
- **Saved data carries over.** Plans, reviews, backups and storage keys are unchanged. Runs saved by earlier Strava syncs still count for automatic matching.
- **Local dev server fixed.** It now serves `setup.js`, `race-catalog.js` and `race-picker-client.js`, which the page loads.

## How it works

1. **Goal.** Choose your marathon, its date and an optional goal time. A goal time is a target, not a prediction.
2. **Plan.** Import a CSV or BUILD JSON plan. You see a preview, and nothing is replaced until you confirm it.
3. **Runs.** Garmin runs sync when you open BUILD and when you return to it. Clear same-day matches go onto the plan automatically. Ambiguous runs wait for you to choose the session.
4. **Review.** Rate how the run went and add notes. Progress and the Build Forecast update from your reviews. Automatic matching never awards a score.

## Garmin setup

1. In Garmin Connect on the web, go to **Settings → Personal API Key → Create Key**. Choose an expiry and copy the key. Garmin shows it only once.
2. In Vercel, open the BUILD project's environment variables and add:
   - `GARMIN_PERSONAL_API_KEY`: the key from step 1.
   - `BUILD_SYNC_CODE` (recommended): any private phrase. Without it, anyone who finds your BUILD URL could read your runs. BUILD asks for the code once per device.
3. Redeploy. `/api/health` should report `garminConfigured: true`.

The key stays on the server. The server swaps it for a bearer token that lasts 24 hours, then reads your runs from Garmin's activity search. The browser only ever sees run summaries: date, name, distance, moving time and average heart rate.

When the key expires, create a new one in Garmin Connect and replace `GARMIN_PERSONAL_API_KEY`. Sync reports "Garmin rejected the personal API key" until you do.

Sync fetches runs from your plan's start date, or the last 120 days if that is earlier, up to 1,000 runs. For anything older, use a Garmin CSV export (**Activity → Other ways to add runs**).

## Run locally

Requires Node.js 20 or later. The app has no runtime npm dependencies.

```sh
npm start             # http://127.0.0.1:8765
npm test              # Node unit tests, including mocked Garmin responses
npm run test:browser  # Playwright mobile walkthrough (needs Chromium)
npm run build         # copies browser assets to public/
```

To try a real sync locally, put the variables above in `.env.local` (it is gitignored) and export them before `npm start`.

## Plan import

Use `sample-plan.csv` or `sample-plan.json` as a template. A CSV needs Week, Day and Title columns. Type, Target, Distance Km and Objective are optional. The supported types are long, marathon, interval, threshold, easy, recovery, strength and cross. Weeks run from 1 to 52.

## Data and privacy

Your plan, runs, reviews and profile live in this browser's local storage. Download a backup from Settings before you switch devices or clear browser data. Backups never contain the Garmin key or the sync code.

## Deployment

GitHub Pages can serve the static app, which covers plan import, CSV runs, manual runs, reviews and backups. Garmin sync needs the `/api/garmin/activities` serverless route, so use Vercel for it.

Earlier release notes live in the git history.
