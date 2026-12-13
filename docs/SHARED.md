# Shared Swift sources

Keep `Shared` beside each project folder. The app targets compile its files directly. The Aresium widget also uses types and views in `AresiumShared`. Check extension builds when changing shared APIs.

## Accounts and settings

An app supplies its service identifier, display name and legal site with `EmpireAppIdentity`. `SettingsApp` takes its accent, notification preference and additional licences. App code can extend both the identity and `AppAccent` with static values. The client uses the bundle identifier for push registration and the service identifier for support. The list of common identities supplies labels and sample services. The server controls access.

`EmpireSession` handles account changes. Use `TokenKeychain` for sessions and reset account data when the session changes. Keep sign-in details out of defaults, fixtures and logs. Aresium’s ledger works independently of sign-in. Test accounts in Debug use in-memory storage.

The shared login integration check is separate from the unit suite. Run `bash scripts/check-shared-login.sh <simulator-udid>` only on a disposable simulator. It writes a temporary value with Empire, reads it with Arestemis and clears it.

## Display and navigation

Use the light and dark colours from `Ink`, `StatusTone` and the app’s accent. Translate English keys into German in the matching catalog. Use the Shared table for UI in this folder. Run the string check and all app suites after a shared change.

`ProvinceMarks` loads signed-in artwork from the hub’s brand directory. The view falls back to an initial. `ProvinceLinkOpener` tries an app link first and a website second. A ring entry needs no registration in this folder.
