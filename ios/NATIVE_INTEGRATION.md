# Native integration boundary

## Data preservation

The web application remains available at its existing origin. Export its BUILD JSON backup and import it from Files on iPhone. Browser cookies and browser localStorage do not transfer to a native application. OAuth tokens must never be put in a training backup.

The native document retains legacy session keys (`week|day|title`) to maintain review associations. Type corrections retain `originalType` and `classificationNote`; corrections never change workout identity. New plan import clears plan-specific reviews only after a preview and user action; activities stay available. Backup restore replaces the complete snapshot. A previous on-device file revision is retained before atomic saves.

Before adding workout title/day editing, introduce stable UUIDs and a migration mapping for legacy keys. Do not change identity fields without moving the associated reviews.

## Native Strava architecture to implement after permission and credential setup

Use a server-controlled OAuth flow with `ASWebAuthenticationSession` on iPhone. The server owns provider secrets and refresh tokens. Bind each state/PKCE transaction to the runner's application identity, use an expiring single-use result code, and exchange it over HTTPS. Store the application's native session in Keychain. Do not place provider access tokens in redirect URLs or UserDefaults.

Provide authenticated, runner-scoped activity and synchronisation APIs. Use provider webhooks plus durable idempotent jobs for timely updates; iOS background execution is not a reliable webhook worker. Native background refresh can reconcile opportunistically, without claiming guaranteed delivery. Respect activity edits, deletions, consent withdrawal and approved retention policies across all derived records.

The existing owner-private Sites deployment uses browser authentication and sealed cookies. It is not automatically a mobile API. Select an appropriate authenticated native API deployment rather than exposing the private web endpoint or copying credentials into the app.

No unimplemented endpoints are called by the native interface. The connection state is explicitly unavailable. Resolve the current Strava analytics/retention restrictions before implementing the requested expanded intelligence.

## Production gates

- Swift package tests and an iOS simulator build pass under Xcode.
- Validate backup parity using an actual exported backup, without replacing the original web data.
- Validate device storage, prior-revision recovery and export failure paths.
- Exercise all screens on small and large iPhones with accessibility settings.
- Configure signing and native OAuth only with the owner's authorised account.
- Complete privacy, provider approval, retention and account-deletion implementation before public distribution.
