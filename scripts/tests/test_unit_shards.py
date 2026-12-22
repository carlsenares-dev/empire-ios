"""Tests of how the unit tests are shared over parts: scripts/test-unit-shards.py, and scripts/test-unit.sh --shard with
made-up suites and a made-up xcodebuild. Run: python3 -m unittest discover -s scripts/tests -v"""
import importlib.util
import pathlib
import re
import shutil
import tempfile
import unittest

from made_up_repo import SCRIPTS, Repo


def load_shards():
    spec = importlib.util.spec_from_file_location("test_unit_shards_module", SCRIPTS / "test-unit-shards.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def runs(filters, suite, app="Aresium"):
    """Whether xcodebuild runs a suite under these filters: named by an -only-testing (itself or the whole bundle), and
    by no -skip-testing."""
    only = {line.split(":", 1)[1] for line in filters if line.startswith("-only-testing:")}
    skip = {line.split(":", 1)[1] for line in filters if line.startswith("-skip-testing:")}
    name = f"{app}Tests/{suite}"
    return bool({name, f"{app}Tests"} & only) and name not in skip


class SharingTests(unittest.TestCase):
    def test_every_suite_is_in_exactly_one_part(self):
        shards = load_shards()
        names = {f"Suite{number}Tests" for number in range(40)}
        for parts in range(2, 6):
            shared = shards.share(names, {"Suite7Tests": 500, "Suite8Tests": 40}, parts)
            self.assertEqual(sorted(name for _, mine in shared for name in mine), sorted(names))

    def test_the_parts_cost_about_the_same(self):
        shards = load_shards()
        names = {f"Suite{number}Tests" for number in range(40)}
        costs = {"Suite0Tests": 90, "Suite1Tests": 60, "Suite2Tests": 60, "Suite3Tests": 25}
        seconds = [seconds for seconds, _ in shards.share(names, costs, 3)]
        self.assertLessEqual(max(seconds) - min(seconds), shards.OTHER)

    def test_a_suite_that_costs_more_than_a_part_has_one_to_itself(self):
        shards = load_shards()
        names = {f"Suite{number}Tests" for number in range(10)}
        self.assertIn((500, ["Suite7Tests"]), shards.share(names, {"Suite7Tests": 500}, 3))

    def test_the_sharing_does_not_depend_on_the_order_the_suites_are_found_in(self):
        shards = load_shards()
        names = [f"Suite{number}Tests" for number in range(20)]
        self.assertEqual(shards.share(names, {}, 3), shards.share(names[::-1], {}, 3))

    def test_the_suites_with_a_cost_are_still_there(self):
        # A renamed suite would silently count as cheap.
        shards = load_shards()
        for app, costs in shards.COSTS.items():
            self.assertEqual(set(costs) - shards.suites(SCRIPTS.parent / app / f"{app}Tests"), set())


class RunnerTests(unittest.TestCase):
    """test-unit.sh --ci --shard=K/N over made-up suites, with a made-up xcodebuild."""

    def setUp(self):
        folder = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder)
        self.repo = Repo(folder)
        self.tests = self.repo.root / "Aresium" / "AresiumTests"
        self.tests.mkdir(parents=True)
        for number in range(7):
            self.suite(f"Suite{number}Tests")
        self.suite("CoverSheetTests")
        self.suite("PickerTimingTests")                                         # skipped whole: it only measures

    def suite(self, name, file=None):
        (self.tests / f"{file or name}.swift").write_text(f"import Testing\n\nstruct {name} {{\n    @Test func a() {{}}\n}}\n")

    def filters(self, part, parts=3):
        """The filters xcodebuild gets for a part."""
        result = self.repo.run("--ci", f"--shard={part}/{parts}", "Aresium")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        run = next(call for call in self.repo.calls if call.startswith("xcodebuild test-without-building "))
        return [argument for argument in run.split() if re.match("-(only|skip)-testing:", argument)]

    def where(self, suite, parts=3):
        """The parts a suite runs in."""
        return [part for part in range(1, parts + 1) if runs(self.filters(part, parts), suite)]

    def test_every_suite_runs_in_exactly_one_part(self):
        parts = [self.filters(part) for part in (1, 2, 3)]
        for suite in ["CoverSheetTests"] + [f"Suite{number}Tests" for number in range(7)]:
            self.assertEqual(sum(runs(filters, suite) for filters in parts), 1, suite)

    def test_a_new_suite_runs_without_being_listed_anywhere(self):
        self.suite("BrandNewTests")
        self.assertEqual(len(self.where("BrandNewTests")), 1)

    def test_a_suite_the_script_does_not_find_runs_in_the_last_part(self):
        self.suite("OddlyNamed")
        self.assertEqual(self.where("OddlyNamed"), [3])

    def test_such_a_suite_runs_even_when_the_last_part_has_no_other(self):
        for file in self.tests.iterdir():
            file.unlink()
        self.suite("CoverSheetTests")
        self.suite("OddlyNamed")
        self.assertEqual(self.where("OddlyNamed", parts=2), [2])

    def test_the_timing_tests_stay_out(self):
        for part in (1, 2, 3):
            filters = self.filters(part)
            self.assertFalse(runs(filters, "PickerTimingTests"))
            self.assertIn("-skip-testing:AresiumTests/EngineTests/timings()", filters)      # a single test of a suite too

    def test_more_parts_than_suites_fails_instead_of_running_everything(self):
        result = self.repo.run("--ci", "--shard=9/12", "Aresium")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("shard 9/12 has no suites", result.stderr)
        self.assertEqual([call for call in self.repo.calls if call.startswith("xcodebuild")], [])


if __name__ == "__main__":
    unittest.main()
