# Contributing

Thank you for helping. Bug reports with clear steps, fixes and translations are all welcome.

## Never post real data

Everything on GitHub is public, and edits and deleted comments can survive elsewhere. So please:

- never attach a real bank export, receipt, listing, account screen or screenshot of your own data, not even a
  shortened or blurred one;
- show a problem with the apps' sample mode (`-sampleData`, see the [README](README.md#try-a-sample)) or with invented
  names, towns, amounts, dates and account numbers;
- if a problem can only be shown with real data, describe it in words instead.

## Code changes

1. Open an issue first for anything bigger than a small fix, so we agree on the direction before you spend time on it.
2. Build and test on a Mac with Xcode 27 and the iOS 27.0 simulator runtime (CI runs the same tests with the
   newest iOS version its Xcode brings):
   ```sh
   bash scripts/test-unit.sh <App>      # or --all
   python3 scripts/strings.py check
   ```
3. Add a test that fails without your change. Test data is invented, like everything else here.
4. Follow the rules in [Development](docs/DEVELOPMENT.md): English in the code and German in the String Catalogs,
   every screen in light and dark, every motion with a Reduce Motion fallback.
5. For a change you can see, add before and after screenshots taken in sample mode.

The bundled Aresium engine is not edited here. Changes to it go to its own repository,
[aresium](https://github.com/carlsenares-dev/aresium), and arrive here through `scripts/aresium-engine.sh`.

## Licence of your contribution

Each part keeps its own terms ([licence inventory](LICENSE.md)). The apps ship through Apple's App Store and TestFlight,
whose terms don't fit the GPL for code by others. So by opening a pull request you confirm that the change is your own work,
license it under the terms of the folder it changes, and also allow the maintainer to distribute it as part of the apps
under other terms.
