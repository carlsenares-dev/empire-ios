"""Tests of scripts/test-unit-watch.py, scripts/test-unit-limit.py, scripts/test-unit-simulator.py and how
scripts/test-unit.sh uses them, with made-up processes in place of xcodebuild and the simulator.
Run: python3 -m unittest discover -s scripts/tests -v"""
import importlib.util
import io
import json
import os
import pathlib
import re
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import textwrap
import threading
import time
import unittest
from unittest import mock

from made_up_repo import IMAGE_UDID, SCRIPTS, SIMULATORS, UDID, Repo, runtime

sys.path.insert(0, str(SCRIPTS))                                                # what the scripts import from each other
FAST = "0.2,0.5,1"                                                            # poll, report after, stop after


def load(script):
    spec = importlib.util.spec_from_file_location(script.removesuffix(".py").replace("-", "_") + "_module", SCRIPTS / script)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_watcher():
    module = load("test-unit-watch.py")
    module.POLL, module.REPORT_AFTER, module.STOP_AFTER = (float(value) for value in FAST.split(","))
    module.TERM_WAIT, module.KILL_WAIT = 2, 2
    return module


def fake_run(source):
    """A made-up xcodebuild: a Python process running `source`."""
    return subprocess.Popen([sys.executable, "-c", textwrap.dedent(source)])


class Folder(unittest.TestCase):
    def setUp(self):
        self.folder = pathlib.Path(tempfile.mkdtemp())
        self.log = self.folder / "App.log"
        self.report = self.folder / "App.stall.txt"
        self.children = []
        # A made-up xcrun first on PATH, so a stop never shuts down a real simulator.
        tools = self.folder / "tools"
        tools.mkdir()
        (tools / "xcrun").write_text("#!/bin/bash\nexit 0\n")
        (tools / "xcrun").chmod(0o755)
        path = mock.patch.dict(os.environ, {"PATH": f"{tools}:{os.environ['PATH']}"})
        path.start()
        self.addCleanup(path.stop)

    def tearDown(self):
        for child in self.children:
            if child.poll() is None:
                child.kill()
            child.wait()
        shutil.rmtree(self.folder)

    def start(self, source):
        child = fake_run(source)
        self.children.append(child)
        return child

    def watch(self, child, left=60):
        """The watcher as test-unit.sh starts it, with short times."""
        return subprocess.run(
            [sys.executable, str(SCRIPTS / "test-unit-watch.py"), str(child.pid), str(self.log), UDID, "App",
             str(self.report), str(left)],
            env={**os.environ, "TEST_UNIT_WATCH_TIMES": FAST}, capture_output=True, text=True, timeout=60)


class StoppingTests(Folder):
    def test_a_stopped_run_is_marked_before_the_first_signal(self):
        # The run exits 0 when stopped, as xcodebuild may: only the mark tells test-unit.sh it was stopped.
        child = self.start(f"""
            import pathlib, signal, sys, time
            log = pathlib.Path({str(self.log)!r})
            def stopped(*_):
                pathlib.Path({str(self.folder / 'seen')!r}).write_text(str(pathlib.Path(str(log) + '.stopped').exists()))
                sys.exit(0)
            signal.signal(signal.SIGTERM, stopped)
            log.write_text('◇ Test run started.\\n')
            while True: time.sleep(0.1)
            """)
        self.watch(child)
        self.assertEqual(child.wait(timeout=10), 0)
        self.assertTrue((self.folder / "App.log.stopped").exists())
        self.assertEqual((self.folder / "seen").read_text(), "True")

    def test_a_run_whose_tests_stop_moving_is_stopped_although_the_log_still_grows(self):
        child = self.start(f"""
            import time
            with open({str(self.log)!r}, 'a', buffering=1) as log:
                log.write('◇ Test stuck() started.\\n')
                while True:
                    log.write('an app line\\n'); time.sleep(0.1)
            """)
        began = time.monotonic()
        result = self.watch(child, left=60)
        self.assertLess(time.monotonic() - began, 15, result.stdout)
        self.assertIsNotNone(child.wait(timeout=10))
        self.assertTrue((self.folder / "App.log.stopped").exists())
        self.assertIn("◇ Test stuck() started.", self.report.read_text())

    def test_a_report_that_cant_be_written_still_lets_the_run_be_stopped(self):
        child = self.start("import time\nwhile True: time.sleep(0.1)")
        self.report = self.folder / "missing" / "App.stall.txt"
        result = self.watch(child)
        self.assertIn("no report", result.stdout)
        self.assertIsNotNone(child.wait(timeout=10))
        self.assertTrue((self.folder / "App.log.stopped").exists())

    def test_a_run_that_ends_by_itself_at_the_deadline_is_left_alone(self):
        watcher = load_watcher()
        child = self.start("import time\ntime.sleep(0.1)")
        watcher.watch(child.pid, str(self.log), UDID, "App", str(self.report), left=0)
        self.assertEqual(child.wait(timeout=10), 0)
        self.assertFalse((self.folder / "App.log.stopped").exists())
        self.assertFalse(self.report.exists())


class BoundTests(Folder):
    # What a killed command leaves behind can still hold its output open, as one stuck in the kernel does.
    HANGS = ["bash", "-c", "sleep 20 & echo $! > \"$0\"; wait"]

    def test_a_command_that_hangs_is_given_up_on_at_its_limit(self):
        watcher = load_watcher()
        began = time.monotonic()
        self.assertIsNone(watcher.run([*self.HANGS, str(self.folder / "pid")], limit=1))
        self.assertLess(time.monotonic() - began, 5)
        os.kill(int((self.folder / "pid").read_text()), signal.SIGKILL)

    def test_a_report_that_hangs_is_left_behind_with_what_it_had_written(self):
        watcher = load_watcher()
        watcher.REPORT_LIMIT = 0.5
        hold = threading.Event()
        self.addCleanup(hold.set)
        watcher.run = lambda command, limit=None: "a line" if command[0] == "uptime" else hold.wait(20) and None
        began = time.monotonic()
        watcher.bounded_report(str(self.log), UDID, "App", str(self.report), 300, "idle")
        self.assertLess(time.monotonic() - began, 5)
        self.assertIn("idle for 300 s", self.report.read_text())
        self.assertIn("== load\na line", self.report.read_text())


    def test_a_bounded_command_keeps_its_status_and_ends_at_its_limit(self):
        def status(*arguments):
            return subprocess.run([sys.executable, str(SCRIPTS / "bounded_run.py"), *arguments], capture_output=True,
                                  timeout=15).returncode
        self.assertEqual(status("5", "bash", "-c", "exit 3"), 3)
        self.assertEqual(status("0.5", "sleep", "20"), 124)

    def test_a_report_of_an_idle_run_gets_no_more_than_the_time_left(self):
        watcher = load_watcher()
        child, limits = self.start("import time\nwhile True: time.sleep(0.1)"), []
        watcher.STOP_AFTER = 60
        watcher.bounded_report = lambda *arguments, limit=None: limits.append(limit)
        watcher.watch(child.pid, str(self.log), UDID, "App", str(self.report), left=1.5)
        self.assertLessEqual(limits[0], 1.0)                                    # while it was idle
        self.assertIsNotNone(child.wait(timeout=10))


class ProcessTests(Folder):
    def test_a_ps_that_hangs_does_not_count_as_the_run_having_ended(self):
        watcher = load_watcher()
        child = self.start("import time\nwhile True: time.sleep(0.1)")
        watcher.run = lambda command, limit=None: None
        self.assertEqual(watcher.state(child.pid, None), "unknown")

    def test_a_ps_that_answers_nothing_for_a_live_run_does_not_count_as_its_end(self):
        watcher = load_watcher()
        child = self.start("import time\nwhile True: time.sleep(0.1)")
        watcher.run = lambda command, limit=None: ""                            # ps failed with no output
        self.assertEqual(watcher.state(child.pid, None), "unknown")

    def test_a_ps_that_hangs_after_the_stop_still_lets_kill_follow(self):
        watcher = load_watcher()
        child = self.start("import signal, time\nsignal.signal(signal.SIGTERM, signal.SIG_IGN)\nwhile True: time.sleep(0.1)")
        time.sleep(0.5)                                                         # its TERM handler is set
        watcher.run = lambda command, limit=None: None
        self.assertTrue(watcher.stop(child.pid, None, str(self.log), UDID))
        self.assertEqual(child.wait(timeout=10), -signal.SIGKILL)

    def test_a_pid_that_now_belongs_to_another_process_is_not_signalled(self):
        watcher = load_watcher()
        child = self.start("import time\nwhile True: time.sleep(0.1)")
        self.assertEqual(watcher.state(child.pid, "Thu Jan  1 00:00:00 1970"), "gone")
        self.assertFalse(watcher.stop(child.pid, "Thu Jan  1 00:00:00 1970", str(self.log), UDID))
        self.assertIsNone(child.poll())
        self.assertFalse((self.folder / "App.log.stopped").exists())

    def test_the_start_time_it_reads_is_the_one_state_compares(self):
        watcher = load_watcher()
        child = self.start("import time\nwhile True: time.sleep(0.1)")
        self.assertEqual(watcher.state(child.pid, watcher.start_time(child.pid)), "running")


class ReadingTests(unittest.TestCase):
    def test_the_main_thread_is_read_from_a_sample(self):
        watcher = load_watcher()
        sample = "\n".join([
            "Call graph:",
            "    790 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)",
            "      790 start  (in dyld)",
            "        790 waitForever  (in App)",
            "    790 Thread_2",
            "      790 other",
        ])
        self.assertEqual([line.strip() for line in watcher.main_thread(sample)],
                         ["790 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)",
                          "790 start  (in dyld)", "790 waitForever  (in App)"])

    def test_a_test_line_read_in_two_parts_still_counts_as_progress(self):
        watcher = load_watcher()
        with tempfile.NamedTemporaryFile("wb", suffix=".log", delete=False) as file:
            path = file.name
        try:
            log = watcher.Log(path, 0)
            line = "◇ Test two() started.\n".encode()
            with open(path, "ab") as file:
                file.write("◇ Test one() started.\n".encode() + line[:2])  # cut inside the first character
            log.read(10)
            with open(path, "ab") as file:
                file.write(line[2:])
            log.read(20)
            self.assertEqual(log.idle(20), 0)
        finally:
            os.unlink(path)

    def test_what_a_stopped_run_came_to_is_told_apart(self):
        watcher = load_watcher()
        passed = "\u200b✔ Test run with 516 tests in 53 suites passed after 380.639 seconds.\n"
        every, ended, before = ("all tests passed, xcodebuild did not return", "the tests had ended, xcodebuild did not return",
                                "stopped before its tests had ended")
        for text, words in ((passed, every),
                            ("✘ Test run with 5 tests in 2 suites failed after 3.0 seconds with 1 issue.\n", ended),
                            ("Test Suite 'OldTests' failed at 2025-01-01 10:00:00.000.\n" + passed, ended),
                            ("✔ Test a() passed after 0.1 seconds.\n✔ Suite A passed after 0.1 seconds.\n", before), ("", before)):
            with tempfile.NamedTemporaryFile("w", suffix=".log") as log:
                log.write(text)
                log.flush()
                self.assertEqual(watcher.outcome(log.name), words)

    def test_the_last_suite_and_test_started_are_named(self):
        watcher = load_watcher()
        with tempfile.NamedTemporaryFile("w", suffix=".log", delete=False) as log:
            log.write("◇ Suite FirstTests started.\n◇ Test one() started.\n✔ Test one() passed after 0.1 seconds.\n"
                      "\u200b◇ Test case passing 1 argument x → 1 to two(x:) started.\nan app line\n")
        try:
            self.assertEqual(watcher.last_started(log.name),
                             ("◇ Suite FirstTests started.", "◇ Test case passing 1 argument x → 1 to two(x:) started."))
        finally:
            os.unlink(log.name)


class RunnerTests(Folder):
    """test-unit.sh --ci with made-up xcrun and xcodebuild on PATH."""

    # Runs until it is stopped, or the run that started it is gone, however that ended.
    HANGS = """
        trap 'exit 0' TERM
        while kill -0 "$PPID" 2>/dev/null; do sleep 0.1; done
        exit 1
        """

    def run_until_stopped(self, *lines):
        """A run whose tests write these lines and then hang."""
        # The watcher dies right after its signal (its simulator shutdown kills it), so only the mark is left.
        repo = Repo(self.folder, tests=f"printf '%s\\n' {shlex.join(lines)}\n" + textwrap.dedent(self.HANGS),
                    shutdown="kill -9 $PPID")
        result = repo.run("--ci", "Empire", TEST_UNIT_WATCH_TIMES=FAST)
        self.assertTrue((repo.root / "build" / "test-unit" / "Empire.log.stopped").exists())
        return result

    def test_a_run_the_watcher_stopped_fails_even_when_xcodebuild_and_its_bundle_say_passed(self):
        result = self.run_until_stopped("◇ Test run started.", "◇ Test stub() started.")
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("1 app runs failed", result.stdout)
        self.assertIn("Empire: stopped before its tests had ended", result.stdout)

    def test_a_run_that_hangs_after_its_last_test_fails_and_says_so(self):
        result = self.run_until_stopped("◇ Test run started.", "✔ Test run with 3 tests in 1 suite passed after 1.000 seconds.")
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("1 app runs failed", result.stdout)
        self.assertIn("Empire: all tests passed, xcodebuild did not return", result.stdout)


    def test_an_xcodebuild_that_does_not_go_after_the_stop_is_not_waited_for(self):
        repo = Repo(self.folder, tests="trap '' TERM\n" + textwrap.dedent(self.HANGS).replace("trap 'exit 0' TERM", ""))
        # A watcher that marks the run as stopped and is gone, with xcodebuild still there.
        (repo.root / "scripts" / "test-unit-watch.py").write_text(
            "import pathlib, sys, time\ntime.sleep(0.5)\n"
            f"if 'test-without-building' in pathlib.Path({str(repo.log)!r}).read_text():\n"
            "    pathlib.Path(sys.argv[2] + '.stopped').write_text('stopped')\n")
        began = time.monotonic()
        result = repo.run("--ci", "Empire", TEST_UNIT_END="30")
        self.assertIn("Empire: stopped (ended by", result.stdout)
        self.assertLess(time.monotonic() - began, 25)


class EndTests(Folder):
    """The hard end over a whole --ci run (test-unit-limit.py)."""

    def test_whatever_hangs_is_killed_at_the_end_of_the_time(self):
        pid = self.folder / "hanging"
        repo = Repo(self.folder, boot=f"echo $$ > '{pid}'; sleep 60")
        began = time.monotonic()
        result = repo.run("--ci", "Empire", TEST_UNIT_END="12", GITHUB_ACTIONS="true")
        self.assertEqual(result.returncode, 124, result.stdout + result.stderr)
        self.assertLess(time.monotonic() - began, 25)
        self.assertIn("ended everything it started", result.stdout)
        self.assertEqual(subprocess.run(["ps", "-p", pid.read_text().strip()], capture_output=True).returncode, 1)
        self.assertEqual(repo.calls[-1], "killall -9 launchd_sim")

    def test_output_nobody_reads_does_not_hold_up_the_end(self):
        pid = self.folder / "child"
        fills = f"import os, sys\nopen({str(pid)!r}, 'w').write(str(os.getpid()))\nwhile True: sys.stdout.write('x' * 4096)"
        hard_end = subprocess.Popen([sys.executable, str(SCRIPTS / "test-unit-limit.py"), "3", sys.executable, "-c", fills],
                                    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.addCleanup(hard_end.stdout.close)
        self.addCleanup(hard_end.kill)
        began = time.monotonic()
        while time.monotonic() - began < 15:
            time.sleep(0.2)
            if pid.exists() and subprocess.run(["ps", "-o", "stat=", "-p", pid.read_text() or "0"], capture_output=True,
                                               text=True).stdout.strip()[:1] in ("", "Z") and time.monotonic() - began > 1:
                return
        self.fail("the command is still there after its limit")

    def test_on_github_the_simulator_is_ended_whatever_the_run_came_to(self):
        repo = Repo(self.folder)
        self.assertEqual(repo.run("--ci", "Empire", GITHUB_ACTIONS="true").returncode, 0)
        self.assertEqual(repo.calls[-1], "killall -9 launchd_sim")
        self.assertNotEqual(repo.run("--ci", "Empire", GITHUB_ACTIONS="true", MADE_UP_BUILD_STATUS="65").returncode, 0)
        self.assertEqual(repo.calls[-1], "killall -9 launchd_sim")

    def test_elsewhere_no_other_simulator_is_touched(self):
        repo = Repo(self.folder)
        self.assertEqual(repo.run("--ci", "Empire").returncode, 0)
        self.assertFalse(any(call.startswith("killall") for call in repo.calls))

    def test_the_times_fit_into_the_workflow_s_limits(self):
        limit, end = map(int, re.search(r"^ci_limit=(\d+) ci_end=(\d+)$", (SCRIPTS / "test-unit.sh").read_text(), re.M).groups())
        workflow = (SCRIPTS.parent / ".github/workflows/ci.yml").read_text().split("\n  unit:")[1]
        job, before, step, *after = (60 * int(minutes) for minutes in re.findall(r"timeout-minutes: (\d+)", workflow))
        watcher = load("test-unit-watch.py")
        # The last report, the stop with a hanging ps at each look, and the simulator's shutdown and deletion.
        self.assertLessEqual(limit + watcher.REPORT_LIMIT + watcher.TERM_WAIT + watcher.KILL_WAIT + 4 * watcher.PROBE_LIMIT
                             + watcher.SHUTDOWN_LIMIT + 30, end)
        self.assertLessEqual(end + 120, step)
        self.assertLessEqual(before + step + sum(after), job)


class OrderTests(Folder):
    """What test-unit.sh starts, and when."""

    def steps(self, repo):
        return [call.split(" -")[0] for call in repo.calls if call.startswith(("xcodebuild", "simctl boot"))]

    def test_on_github_the_app_is_built_before_the_simulator_boots_and_the_tests_come_last(self):
        repo = Repo(self.folder)
        result = repo.run("--ci", "Empire")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.steps(repo), ["xcodebuild build-for-testing", "simctl bootstatus", "xcodebuild test-without-building"])
        self.assertTrue(all("-enableCodeCoverage NO" in call for call in repo.calls if call.startswith("xcodebuild")))

    def test_every_app_is_built_and_the_simulator_boots_once(self):
        repo = Repo(self.folder)
        repo.run("--ci", "Empire", "Arestemis")
        self.assertEqual(self.steps(repo), ["xcodebuild build-for-testing", "simctl bootstatus", "xcodebuild test-without-building",
                                            "xcodebuild build-for-testing", "xcodebuild test-without-building"])

    def test_the_app_after_a_stopped_one_gets_a_booted_simulator_again(self):
        repo = Repo(self.folder, tests=RunnerTests.HANGS)
        repo.run("--ci", "Empire", "Arestemis", TEST_UNIT_WATCH_TIMES=FAST)
        self.assertEqual(self.steps(repo), 2 * ["xcodebuild build-for-testing", "simctl bootstatus",
                                                "xcodebuild test-without-building"])

    def test_a_broken_build_fails_without_a_boot_or_a_test(self):
        repo = Repo(self.folder)
        result = repo.run("--ci", "Empire", MADE_UP_BUILD_STATUS="65")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.steps(repo), ["xcodebuild build-for-testing"])
        self.assertIn("1 app runs failed", result.stdout)

    def test_a_local_run_is_one_xcodebuild_test(self):
        repo = Repo(self.folder)
        result = repo.run("Empire")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.steps(repo), ["xcodebuild test"])
        self.assertFalse(any("-enableCodeCoverage" in call for call in repo.calls))


class SimulatorTests(Folder):
    """Which simulator the tests run in (test-unit-simulator.py)."""

    def choose(self, github, simulators=SIMULATORS, sdk="27.2", major=None):
        chooser, self.created = load("test-unit-simulator.py"), []
        def output(*command):
            if command[1] == "create":
                self.created.append(command[3:])
            return {"list": json.dumps(simulators), "create": UDID, "iphonesimulator": sdk}[command[1]] + "\n"
        chooser.output = output
        with mock.patch("sys.stderr", io.StringIO()) as said:
            chosen = chooser.choose(github, major)
        return chosen, said.getvalue()

    def test_on_github_it_is_the_image_s_own_for_the_selected_xcode(self):
        self.assertEqual(self.choose(True), ((IMAGE_UDID, 0, "iPhone 17, iOS 27.2"), ""))
        self.assertEqual(self.created, [])

    def test_on_a_mac_it_is_a_new_one_with_27_0(self):
        self.assertEqual(self.choose(False), ((UDID, 1, "iPhone 17, iOS 27.0"), ""))
        self.assertEqual(self.created, [("iPhone 17", "iOS-27.0")])

    def test_an_image_without_one_gets_a_new_one_with_the_newest_runtime_and_says_so(self):
        chosen, said = self.choose(True, sdk="27.4")
        self.assertEqual(chosen, (UDID, 1, "iPhone 17, iOS 27.2"))
        self.assertEqual(self.created, [("iPhone 17", "iOS-27.2")])
        self.assertIn("no iPhone 17 with iOS 27.4; creating one with iOS 27.2", said)

    def test_a_newer_runtime_is_not_taken_for_an_older_one_by_its_text(self):
        simulators = {"runtimes": [runtime("27.9"), runtime("27.10")], "devices": {}}
        self.assertEqual(self.choose(True, simulators)[0][2], "iPhone 17, iOS 27.10")

    def test_without_the_runtime_it_needs_a_mac_run_stops(self):
        with self.assertRaisesRegex(SystemExit, "27.0 simulator runtime is required"):
            self.choose(False, {"runtimes": [runtime("27.2")], "devices": {}})

    def test_a_named_ios_gets_a_new_one_with_its_newest_version_anywhere(self):
        simulators = {"runtimes": [runtime("27.2"), runtime("26.4"), runtime("26.10"), runtime("26.5")], "devices": {}}
        for github in (True, False):
            self.assertEqual(self.choose(github, simulators, major="26")[0], (UDID, 1, "iPhone 17, iOS 26.10"))
            self.assertEqual(self.created, [("iPhone 17", "iOS-26.10")])

    def test_without_the_named_ios_a_run_stops(self):
        for github in (True, False):
            with self.assertRaisesRegex(SystemExit, "iOS 26 simulator runtime is required"):
                self.choose(github, major="26")

    def test_the_image_s_simulator_runs_the_tests_and_is_not_deleted(self):
        repo = Repo(self.folder)
        result = repo.run("--ci", "Empire", GITHUB_ACTIONS="true")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(f"id={IMAGE_UDID}", next(call for call in repo.calls if call.startswith("xcodebuild test")))
        self.assertFalse({"simctl create", "simctl delete"} & set(repo.calls))
        self.assertIn("Simulator: iPhone 17, iOS 27.2 (the machine's own)", result.stdout)
        self.assertRegex(result.stdout, "Total: .*; iPhone 17, iOS 27.2")

    def test_a_mac_run_deletes_the_simulator_it_created(self):
        for ci in ((), ("--ci",)):
            repo = Repo(pathlib.Path(tempfile.mkdtemp(dir=self.folder)))
            self.assertEqual(repo.run(*ci, "Empire").returncode, 0)
            self.assertIn(f"id={UDID}", next(call for call in repo.calls if call.startswith("xcodebuild test")))
            self.assertEqual([call for call in repo.calls if call in ("simctl create", "simctl delete")],
                             ["simctl create", "simctl delete"])

    def test_a_boot_that_failed_is_not_reported_as_booted_and_the_tests_still_start(self):
        result = Repo(self.folder, boot="exit 1").run("--ci", "Empire")
        self.assertIn("Simulator not booted after", result.stdout)
        self.assertIn("Empire: 3 tests, 0 failures", result.stdout)


if __name__ == "__main__":
    unittest.main()
