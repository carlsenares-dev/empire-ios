"""Which suites one part of an app's unit tests runs, as xcodebuild filters, one per line (test-unit.sh --shard=K/N).

    test-unit-shards.py <app> <K> <N> [<test left out of every part> ...]

The suites are shared out by what they cost on GitHub, the most expensive first, each to the part with the least to do
so far. Every part works this out for itself from the same files, so the parts fit together. Parts before the last name
their suites; the last runs the whole bundle without the others' suites, so a suite this script does not find still runs,
there and once."""
import pathlib
import re
import sys

# Seconds a suite takes on GitHub's runners, for those far above the rest (medians of several runs, without the minutes
# in which a runner stood still). Only the balance depends on this list: a suite that isn't here counts as OTHER, and a
# name here without a suite counts for nothing.
COSTS = {
    "Aresium": {
        "CoverSheetTests": 630,
        "ImportFormatsDeletedOutsideTests": 170,
        "ImportFormatOrdersPoundsOutsideTests": 150,
        "ImportSeveralFormatsDollarsOutsideTests": 145,
        "ImportTwoAccountsEurosOutsideTests": 140,
        "ImportFormatsApartOutsideTests": 135,
        "ImportFormatsOddOutsideTests": 125,
        "ImportSeveralFormatsEurosOutsideTests": 125,
        "ImportSeveralFormatsPoundsOutsideTests": 125,
        "ImportFormatOrdersEurosOutsideTests": 120,
        "ImportTwoAccountsPoundsOutsideTests": 120,
        "ImportYearDollarsOutsideTests": 120,
        "ImportFitsOutsideTests": 115,
        "ImportOverlapCountsOutsideTests": 115,
        "ImportOneFormatOutsideTests": 110,
        "ImportYearPoundsOutsideTests": 110,
        "ImportStopsOutsideTests": 105,
        "ImportWhichAccountOutsideTests": 100,
        "ImportMixedYearOutsideTests": 95,
        "TourTests": 90,
        "CategoryRestoreTests": 85,
        "ImportYearEurosOutsideTests": 85,
        "ImportOddFilesOutsideTests": 80,
        "ImportAnswerHoldsOutsideTests": 65,
        "LookAroundTests": 60,
        "DisplayAndFirstRunTests": 55,
        "ImportQuietYearOutsideTests": 55,
        "ImportTwiceOutsideTests": 55,
        "ImportOldStoreOutsideTests": 50,
        "ImportCurrencyTests": 45,
        "ImportFitTests": 45,
        "ImportLeftOutWordsOutsideTests": 45,
        "ImportOverlapTests": 45,
        "ImportPaypalOutsideTests": 45,
        "ImportTwoSpellingsOutsideTests": 45,
        "ImportTwoFormatsTests": 40,
        "ImportFormatsShownOutsideTests": 35,
        "ImportSaysWhatDiffersOutsideTests": 35,
        "ExactChoiceTests": 30,
        "CategorySideTests": 25,
        "ImportFileAccountBackupOutsideTests": 25,
        "HomeCurrencyStoreTests": 20,
        "ImportHistoryTests": 20,
        "ImportShownIsSavedOutsideTests": 20,
        "OriginalRowsTests": 20,
        "PaybackRestoreTests": 20,
    },
}
OTHER = 4

SUITE = re.compile(r"^(?:@\w+(?:\([^)\n]*\))?\s+)*(?:final\s+)?(?:struct|class|enum|actor)\s+(\w+Tests)\b", re.M)


def suites(folder):
    """The top-level types named ...Tests in the folder's test files that hold tests."""
    names = set()
    for path in pathlib.Path(folder).glob("*.swift"):
        text = path.read_text()
        if "@Test" in text or "func test" in text:
            names.update(SUITE.findall(text))
    return names


def share(names, costs, parts):
    """[(seconds, [suite, ...]), ...], one for each part; every name is in exactly one of them."""
    shared = [[0, []] for _ in range(parts)]
    for name in sorted(names, key=lambda name: (-costs.get(name, OTHER), name)):
        part = min(shared, key=lambda part: part[0])
        part[0] += costs.get(name, OTHER)
        part[1].append(name)
    return [(seconds, sorted(suites)) for seconds, suites in shared]


def main(app, part, parts, left_out):
    # A suite left out whole costs nothing; it stays with the last part, where test-unit.sh skips it.
    names = {name for name in suites(f"{app}/{app}Tests") if f"{app}Tests/{name}" not in left_out}
    shared = share(names, COSTS.get(app, {}), parts)
    seconds, mine = shared[part - 1]
    if part < parts and not mine:                                               # the last part still has what isn't found
        sys.exit(f"{app}: shard {part}/{parts} has no suites.")
    print(f"{app}: shard {part}/{parts} runs {len(mine)} suites, about {seconds} s on GitHub: {' '.join(mine)}",
          file=sys.stderr)
    if part < parts:
        return [f"-only-testing:{app}Tests/{name}" for name in mine]
    others = sorted(name for _, theirs in shared[:-1] for name in theirs)
    return [f"-only-testing:{app}Tests"] + [f"-skip-testing:{app}Tests/{name}" for name in others]


if __name__ == "__main__":
    print("\n".join(main(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4:])))
