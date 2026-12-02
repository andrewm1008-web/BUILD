# BUILD for iPhone

Native SwiftUI project for the revised design. Requires Xcode 26 or newer with an iOS 26 SDK. The app target is iPhone, iOS 26+. The separate Foundation-only BuildCore package can be tested on macOS with Swift 6.

## Open and run

1. Open `BUILD.xcodeproj` in Xcode.
2. Select the shared **BUILD** scheme and an iPhone simulator running iOS 26 or newer.
3. Build and Run. For a physical iPhone, select your signing team under Signing & Capabilities and use a unique bundle identifier instead of `com.example.build.marathon`.
4. Import the supplied plan using Files, or restore a JSON backup exported from the existing BUILD web app.

The supplied real plan is in `Tests/BuildCoreTests/Fixtures/plan.json` and `plan.csv`. It is not automatically installed as the runner's training. No example activities or forecast values are generated.

## Design

Warm paper in light mode and charcoal in dark mode; restrained red accents, native serif headings, generous spacing, readable training numbers. No photographic or decorative content images. SF Symbols identify system controls; the app icon is a simple BUILD monogram.

SwiftUI TabView, NavigationStack, Form, List, native pickers, sheets, file import/export and Charts provide the interface. iOS 26 supplies genuine Liquid Glass on navigation. Primary actions use `glassProminent`; secondary import controls use `glass`. Content cards remain plain for legibility. The score transition respects Reduce Motion; native components adapt to system accessibility settings. Dynamic Type, VoiceOver labels, light/dark/system appearance and save feedback are included in source and still need runtime verification.

## Implemented in source

- Goal editing, race countdown and target pace; no race date inferred from a race name.
- Home, weekly Plan, session detail, Review, Progress and Settings.
- CSV and plan JSON import, full preview, explicit optional type corrections and original-type provenance.
- Existing BUILD v1 JSON backup import/export with plan, activities, reviews and match identity.
- Atomic local storage in Application Support with a previous revision and device file protection.
- Manual run entry, conservative matching of restored Strava activities, manual matching corrections and session reviews.
- Existing execution weights, Modified=58, explicit-miss adjustments and evidence-gated execution outlook. No race-time prediction.
- Native interactive charts for reviewed running distance and weekly execution.
- Recorded observations separated from interpretation and evidence limits.

## Verification status

**Xcode and the iOS SDK are absent on the development Mac. This project has not been compiled, run in Simulator, installed on an iPhone, or submitted to TestFlight.** No native screenshot or successful build is claimed.

Static checks performed: all Swift sources parsed with the tree-sitter Swift grammar; Xcode project and privacy property lists validated; shared scheme XML and asset manifests checked; project source references and real-plan invariants checked. These checks do not type-check SwiftUI or validate platform API behaviour.

Eight Swift Testing cases are supplied for real-plan import, blank distances, CSV quoting/errors, backup round-trip, timezone/calendar arithmetic, scoring parity, matching and persistence rollback safeguards. **They have not been executed** because Swift/Xcode cannot run here. Once Xcode is installed, run:

```sh
./scripts/verify.sh
```

Then check the app on iPhone in light/dark mode, large accessibility text, Reduce Motion, Reduce Transparency, locked/unlocked device states, and import/export through Files.

## What remains

Live native Strava authorisation and background delivery are not implemented. The existing web application's cookie-based OAuth is not treated as an iPhone connection. No secrets are embedded. The connection screen reports “Not configured”. Provider analytics/storage permissions, a native-capable backend and real credentials must be resolved before this can work.

Cloud account storage, cross-device sync, push notifications, widgets, calibrated finish-time forecasting, App Store metadata/screenshots and TestFlight distribution remain future work. The existing private website and its data are unchanged.

The supplied privacy manifest declares app-local UserDefaults for preferences (CA92.1), no tracking, and no off-device data collection in this version. Reassess it when adding integrations or analytics.
