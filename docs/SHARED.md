# Shared Swift sources

Keep `Shared` beside each project folder. The app targets compile its files directly. The Aresium widget also uses types and views in `AresiumShared`. Check extension builds when changing shared APIs.

## Accounts and settings

An app supplies its service identifier, display name and legal site with `EmpireAppIdentity`. `SettingsApp` takes its accent, notification preference and additional licences. App code can extend both the identity and `AppAccent` with static values. The client uses the bundle identifier for push registration and the service identifier for support. The list of common identities supplies labels and sample services. The server controls access. An identity can move Appearance out of Settings → General onto the app's own look page (`appearanceInOwnLook`; that page places `AppearanceSettingsRow`). It can also give the pages pushed inside Settings a plain back chevron instead of the system's round button (`plainSettingsBack`; each pushed page takes `settingsBack()`, which keeps the system's back swipe). Every other app's Settings stays as it is.

`EmpireSession` handles account changes. Use `TokenKeychain` for sessions and reset account data when the session changes. Keep sign-in details out of defaults, fixtures and logs. Aresium’s ledger works independently of sign-in. Test accounts in Debug use in-memory storage.

The shared login integration check is separate from the unit suite. Run `bash scripts/check-shared-login.sh <simulator-udid>` only on a disposable simulator. It writes a temporary value with Empire, reads it with Arestemis and clears it.

## Display and navigation

An app's look travels with its identity: `EmpireAppIdentity.look` (`AppLook` in `Design/AppLook.swift`) holds the faces for words and figures, the colours, the accent, the switch colour, the card surface and an optional extra appearance after Like the iPhone, Light and Dark. Its defaults are the Empire look, so an app that sets nothing draws as before. Pass the identity to `AppRoot(identity:)`; the root resolves the stored appearance, the extra appearance and any held scheme into one `WindowLook` for the window, its sheets and the privacy cover, which is its own window and gets the look handed in. A shared piece draws with `drawnLook` from the environment (`lookFont`, `lookNumberFont`, `LookColor`), never with `AppFont` or `Ink` directly, so it follows every app's look. App screens outside the shared pieces may keep `Ink`, `StatusTone` and the app's accent, in light and dark pairs. A choice that changes the look is written through `changeLook` from the environment, so the whole window, sheets included, fades from the old look to the new one (`LookFade`, held by `AppRoot`); pass `fading: false` for the choice already chosen. Aresium chooses its look in one place at launch (`AresiumLaunchLook`). Translate English keys into German in the matching catalog. Use the Shared table for UI in this folder. Run the string check and all app suites after a shared change.

`ProvinceMarks` loads signed-in artwork from the hub’s brand directory. The view falls back to an initial. `ProvinceLinkOpener` tries an app link first and a website second. A ring entry needs no registration in this folder.
