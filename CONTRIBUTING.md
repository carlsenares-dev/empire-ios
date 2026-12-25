# Reporting problems and ideas

Thank you for helping. Please open an issue for a bug, with clear steps, for a wrong or awkward translation, or for an
idea. Pull requests are open only to the maintainer, so describe the change you would like instead of sending code.

## Never post real data

Everything on GitHub is public, and edits and deleted comments can survive elsewhere. So please:

- never attach a real bank export, receipt, listing, account screen or screenshot of your own data, not even a
  shortened or blurred one;
- show a problem with the apps' sample mode (`-sampleData`, see the [README](README.md#try-a-sample)) or with invented
  names, towns, amounts, dates and account numbers;
- if a problem can only be shown with real data, describe it in words instead.

Report a security or privacy problem [privately](SECURITY.md), not as an issue.

## Changing your own copy

The [licence inventory](LICENSE.md) says what each part allows.

1. Build and test on a Mac with Xcode 27 and the iOS 27.0 simulator runtime (CI runs the same tests with the
   newest iOS version its Xcode brings):
   ```sh
   bash scripts/test-unit.sh <App>      # or --all
   python3 scripts/strings.py check
   ```
2. [Development](docs/DEVELOPMENT.md) has the rules the code follows: English in the code and German in the String
   Catalogs, every screen in light and dark, every motion with a Reduce Motion fallback, and invented test data.

The bundled Aresium engine is not edited here. It has its own repository,
[aresium](https://github.com/carlsenares-dev/aresium), and arrives here through `scripts/aresium-engine.sh`.
