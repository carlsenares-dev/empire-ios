# Empire for iPhone

Three native iPhone apps and the Swift code they share: Aresium for your own finances, Arestemis for saved searches and
price watches, and Ares Empire for the account that ties them together.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/apps-dark.png">
  <img src="docs/images/apps-light.png" alt="Aresium, Arestemis and Ares Empire side by side, each showing its sample data" width="100%">
</picture>

| App | What you can do | Xcode project |
| --- | --- | --- |
| [Aresium](docs/apps/Aresium.md) | Import bank exports, sort payments, match receipts and see recurring costs, all on the phone. No account needed. On the [App Store](https://aresium.de/app). | [Aresium](Aresium/Aresium.xcodeproj) |
| [Arestemis](docs/apps/Arestemis.md) | Save searches, review listings and follow prices or changes to a page. | [Arestemis](Arestemis/Arestemis.xcodeproj) |
| [Ares Empire](docs/apps/AresEmpire.md) | See the apps available to your account, open one or ask for access. | [Empire](Empire/Empire.xcodeproj) |

Aresium sorts payments with the [Aresium engine](https://github.com/carlsenares-dev/aresium), bundled at a pinned
commit. Live use of Arestemis and Ares Empire needs an Ares account.

## Try a sample

Open a project in Xcode 27.1, select its app scheme and choose an iPhone simulator. Add `-sampleData` to the Run
action's Debug launch arguments. Each app opens with invented content and only pretends to send, leave or delete. Remove the
argument to leave sample mode.

All three apps support English and German, light and dark. They compile the [shared Swift sources](docs/SHARED.md)
directly from this checkout.

## Build and test

On a Mac with the iPhone 17 simulator and the iOS 27.0 runtime, run these from the repository root.

```sh
bash scripts/test-unit.sh --all
python3 scripts/strings.py check
```

The runner creates a simulator and removes it when finished. Simulator builds need no development team. See
[Development](docs/DEVELOPMENT.md) for the targets, sample generators, UI checks and release verification.

## Where things are

| Folder | What it holds |
| --- | --- |
| `Aresium/`, `Arestemis/`, `Empire/` | Each app: its Xcode project, app code, widgets and tests |
| `Shared/` | Login, accounts, Settings, languages, light and dark, push, support: code every app compiles |
| `scripts/` | Test runner, string catalog tool, engine refresh, sample generators, release checks |
| `docs/` | How each app and the shared code work, and how to develop |

## State

The apps are under active development. Aresium is on the App Store; the others are tested through TestFlight.
Problems and ideas are welcome as issues: read [how to report them](CONTRIBUTING.md) first, and report security or
privacy problems [privately](SECURITY.md).

## Licensing

[Aresium](Aresium/LICENSE), its documentation and the engine refresh script use GPL-3.0-only. [Shared](Shared/LICENSE)
uses MIT. Arestemis and Ares Empire use PolyForm Noncommercial 1.0.0. These licences do not grant rights to the names,
icons or artwork. The [licence inventory](LICENSE.md) lists the separate terms for the bundled engine, data, fonts and
tools.
