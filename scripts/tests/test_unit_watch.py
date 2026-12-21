"""Tests of scripts/test-unit-watch.py and how scripts/test-unit.sh uses it, with made-up processes in place of
xcodebuild and the simulator. Run: python3 -m unittest discover -s scripts/tests -v"""
import importlib.util
import json
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile
import textwrap
import time
import unittest
from unittest import mock

SCRIPTS = pathlib.Path(__file__).resolve().parent.parent
UDID = "00000000-0000-0000-0000-00000000ABCD"
FAST = "0.2,0.5,1"                                                            # poll, report after, stop after


def load_watcher():
    spec = importlib.util.spec_from_file_location("test_unit_watch_module", SCRIPTS / "test-unit-watch.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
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

    def test_a_run_the_watcher_stopped_fails_even_when_xcodebuild_and_its_bundle_say_passed(self):
        root = self.folder / "repo"
        (root / "scripts").mkdir(parents=True)
        for name in ("test-unit.sh", "test-unit-watch.py", "test-unit-result.py"):
            shutil.copy(SCRIPTS / name, root / "scripts" / name)
        tools = self.folder / "bin"
        tools.mkdir()
        runtimes = json.dumps({"runtimes": [{"identifier": "iOS-27-0", "isAvailable": True, "version": "27.0",
                                             "name": "iOS 27.0"}]})
        passed = json.dumps({"testFailures": [], "totalTestCount": 3, "skippedTests": 0, "failedTests": 0,
                             "result": "Passed", "startTime": 0, "finishTime": 1})
        # The watcher dies right after its signal (its simulator shutdown kills it), so only the mark is left.
        (tools / "xcrun").write_text(textwrap.dedent(f"""\
            #!/bin/bash
            case "$1 $2" in
              "simctl list") echo '{runtimes}' ;;
              "simctl create") echo {UDID} ;;
              "simctl shutdown") kill -9 $PPID ;;
              "simctl delete") ;;
              "xcresulttool get") if [ "$4" = summary ]; then echo '{passed}'; else echo '{{"testNodes": []}}'; fi ;;
              *) exit 1 ;;
            esac
            """))
        (tools / "xcodebuild").write_text(textwrap.dedent("""\
            #!/bin/bash
            trap 'exit 0' TERM
            echo '◇ Test run started.'; echo '◇ Test stub() started.'
            while kill -0 "$PPID" 2>/dev/null; do sleep 0.1; done                # gone with the run, however that ended
            exit 1
            """))
        for tool in tools.iterdir():
            tool.chmod(0o755)
        result = subprocess.run(
            ["bash", str(root / "scripts" / "test-unit.sh"), "--ci", "Empire"],
            env={**os.environ, "PATH": f"{tools}:{os.environ['PATH']}", "TEST_UNIT_WATCH_TIMES": FAST},
            capture_output=True, text=True, timeout=120)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("1 app runs failed", result.stdout)
        self.assertTrue((root / "build" / "test-unit" / "Empire.log.stopped").exists())


if __name__ == "__main__":
    unittest.main()
