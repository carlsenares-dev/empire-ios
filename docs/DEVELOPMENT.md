# Developing the iPhone apps

Each folder contains the project and scheme of the same name. For example, run `open Aresium/Aresium.xcodeproj`. The apps use Swift 6, SwiftUI and Apple frameworks. The deployment target is iOS 26. The app and widget use folder-synchronized groups. Keep shared sources safe for app extensions.

## Where to start

Each app has its own tests in `<App>/<App>Tests`. Pass a scheme name such as `Empire` to `scripts/test-unit.sh` to run a single app. [Shared code](SHARED.md) covers sessions, notifications, settings and UI conventions.

For [Empire](apps/AresEmpire.md), follow `EmpireData` through `EmpireStore` to `EmpireRing`. To change a sample, edit `scripts/empire-fixtures.py`, run it with Python 3 and review both the preview and test JSON. The script runs offline.

For [Arestemis](apps/Arestemis.md), start with `ArestemisAPI`, `ArestemisStore` and the presentation models. Keep the four search forms and their draft types in sync. The JSON in `Samples` and `ServerSamples` is fictional. Update decoding and presentation tests together. The tour has its own localized examples in `TourData`.

## Follow a payment

1. In `Aresium/Aresium/Model`, `ImportStore` coordinates incoming files. `AresiumEngine` bridges JavaScriptCore to the bundled readers. For an unknown layout, `LayoutDraft` holds the column choices. `PhoneImports` handles admission and overlapping imports.
2. `PhoneStore` defines the versioned SwiftData schemas. `PhoneLedger` owns mutations. Preserve original bank fields when editing a display name or category. Add a schema version when stored models change and run the migration and export tests.
3. `PhoneBackend` builds the engine input. `DashboardStore` presents the result to the screens. Keep aggregation in the model. Check both the payment list and the headline totals when changing counting rules.
4. `Aresium/AresiumShared` contains types used by the app and widget. `WidgetSnapshotPublisher` updates the snapshot. Test the locked, missing and stale states in addition to the current month.
5. The reusable SwiftUI components, language selection, fonts and support code live in `Shared`. Use the shared light and dark colour pairs. Write English keys and put German translations in the matching catalog. Shared code must use its folder's table.

## Local checks

```sh
bash scripts/test-unit.sh --all
bash scripts/test-unit.sh --timing Aresium
python3 scripts/strings.py sync
python3 scripts/strings.py check
```

The first command runs correctness tests with ad hoc simulator signing. The second runs the separate measurement inventory. Each replaces its previous result in `build/test-unit`. Pass `--keep-simulator` to inspect the simulator afterwards. On hosted runners, `--ci` excludes six receipt tests that require Vision barcode detection and reports any isolated failure that passes on retry. Run the full local suite for receipt changes. CI runs Aresium in five parts on five machines with `--shard=K/N Aresium`: `scripts/test-unit-shards.py` shares the suites out by what they cost there, and the last part takes whatever is left of the bundle, so the parts together run the same tests as one `--ci` run and a new suite needs no entry anywhere. Only a suite that takes 20 seconds or more there belongs in its `COSTS`; otherwise one part gets too much work and runs out of time. With `--ci`, the app is built before its simulator boots, and the tests start once the simulator has booted and the machine is quiet (at most eight minutes later), without code coverage: a hosted runner has too little memory for all of it at once. With `--ci`, a run whose log stays silent for four minutes gets a report of what the app is doing (`build/test-unit/<App>.stall.txt`, kept as the job's `test-logs-…` artifact); after ten silent minutes, or 46 minutes in all, the run is ended, so the job still keeps its logs and results. A run that hangs after its last test fails too and says "all tests passed, xcodebuild did not return".

String sync runs Xcode's extraction and edits the catalogs. Review removals and fill new translations before running the check. The check validates translations and placeholders. Pull requests and pushes to main run both the check and the CI unit suite in one job.

`TEST_UNIT_IOS=26 bash scripts/test-unit.sh Aresium` runs the tests on the newest installed iOS 26 simulator, the oldest iOS the apps support. Run it before a release.

## Test data and UI checks

Use fictional examples that you can explain and reproduce. Never attach a real statement, receipt, export or screen capture to an issue. In Aresium the Debug argument `-sampleData` opens the read-only widget gallery fixture. For editable data, use `-samplePhone` to import the tour and test files into a temporary ledger. Use `-samplePhoneEmpty` to start empty. With either, `-homeCurrency GBP` puts the made-up data in another home currency, and `-sampleFormerHome` (with `-samplePhone`) adds entries, balances and an account from a former one.

The made-up UK and US bank files and PayPal files are in [uk-us](../Aresium/AresiumTests/Fixtures/uk-us/README.md), with the sums to expect of each file and of two stores. They belong to the test target only. Keep them equal to the engine's when its revision changes.

With AXe available, run the tap-through on its own simulator in each language.

```sh
python3 scripts/smoke-ios/run.py Aresium --language en --appearance light
python3 scripts/smoke-ios/run.py Aresium --language de --appearance dark
```

`python3 scripts/smoke-ios/run.py Aresium --imports` runs something else: it imports the UK and US files above into the app's own store, on an iPhone set to each country, and compares every month on the screen with the files' sums. It uses the Debug argument `-importFile <path>`, once per file, which imports a file at launch as if you had picked it. The argument works beside `-samplePhoneEmpty` and on the app's own store, so use it only on a simulator.

Run `node scripts/aresium-fixtures.mjs` with Node 22 or later to regenerate the widget example, read-only dashboard and iPhone reader results. This uses the bundled engine locally. The frozen Node results check Swift decoding and JavaScriptCore parity. Review their changes against the intended rules before accepting them. The generator does not replace the bank input files or the historical store schemas.

## Signing and release checks

A simulator needs no signing file. Each project reads its own optional signing file for Release. For example, for an Aresium device release, create the ignored file `Aresium/Signing.local.xcconfig` with a line setting `DEVELOPMENT_TEAM` to your team identifier. Release includes it through `Aresium/Release.xcconfig`. Distribution also needs rights to the bundle and group identifiers. Keep any local signing changes out of patches.

For an Aresium simulator launch that opens the local ledger, build with `CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO`. Ad hoc signing gives the simulator app its Keychain and App Group entitlements.

The [engine revision](../Aresium/Aresium/Engine/engine-version.txt) must contain exactly one public commit ID. A pending revision blocks release. The app uses the SHA-256 digest of the bundled script to decide when to rebuild learned sorting keys. To refresh, set that file to the reviewed 40-character commit from [aresium](https://github.com/carlsenares-dev/aresium). Run `bash scripts/aresium-engine.sh` with Git, Node and npm. It fetches that commit into a temporary checkout, installs locked dependencies, builds the bundle and updates the database and notices, and copies both dashboard parity files and both timing inputs from `dist/`. The iPhone parser fixtures remain separate. This requires network access. Regenerate and review fixture results, then run the checks above.

Before distributing any archive, audit the app inside it.

```sh
python3 scripts/check-release-resources.py --app Aresium --bundle build/Aresium.xcarchive/Products/Applications/Aresium.app
```

Use the matching scheme and bundle path for each app. The Aresium audit checks the app and extension resources, compares the archived engine files with the checkout and asks the public commits API anonymously for the exact revision. An inaccessible or mismatched revision fails the check. The check cannot prove the JavaScript was built from the named source. Retain the reviewed refresh output with its pin.
