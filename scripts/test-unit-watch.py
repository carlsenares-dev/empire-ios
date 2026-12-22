"""Watch one xcodebuild test run of `scripts/test-unit.sh --ci` and end it in time.

    test-unit-watch.py <xcodebuild pid> <log> <simulator udid> <app> <report> <seconds left>

A hosted runner can hold the app's main thread for many minutes inside one step of a test. A test's own wait can't end
that, and the job limit then ends the machine with its logs. So this watcher:
- writes what the app in the run's own simulator is doing to <report> once the run has been idle for REPORT_AFTER
  seconds: the last test started, a short `sample` of the app's process, and the machine's load and memory. Idle means
  the log has stopped growing, or, once tests run, no test has started or ended. It waits REPORT_LIMIT seconds for the
  report, then goes on without the rest of it, and never past <seconds left>;
- ends the run when it has been idle for STOP_AFTER seconds or <seconds left> are used up. Before its first signal it
  creates `<log>.stopped`, which makes test-unit.sh fail the run whatever xcodebuild says, and holds what happened in
  words (that every test had passed and xcodebuild did not return, or that the run was stopped); then it stops xcodebuild
  (TERM, then KILL) and shuts down the run's own simulator, so the steps after it can keep the results.

It signals only the pid it was given, and only while that pid is still the process it started watching; it shuts down
only the simulator with the given udid. It exits once xcodebuild has gone.

TEST_UNIT_WATCH_TIMES="<poll>,<report after>,<stop after>" (seconds) shortens the times for this script's tests."""
import os
import re
import signal
import sys
import threading
import time

import bounded_run

POLL, REPORT_AFTER, STOP_AFTER = 5, 240, 600
SAMPLE_SECONDS = 3
PROBE_LIMIT = 10                  # each quick look (ps, uptime, ...), so a starved machine can't eat the time to stop
SAMPLE_LIMIT = 30
REPORT_LIMIT = 60                 # the whole report
SHUTDOWN_LIMIT = 60
TERM_WAIT, KILL_WAIT = 20, 10
MAIN_THREAD_LINES = 60

# Swift Testing's and XCTest's start lines; Swift Testing puts a zero-width space before some.
SUITE_STARTED = re.compile(r"^[\u200b\s]*(◇ Suite \S+ started\.|Test Suite '.*' started)")
TEST_STARTED = re.compile(r"^[\u200b\s]*(◇ Test .* started\.|Test Case '.*' started\.)")
# Any line that says a test or suite started or ended: the run is moving.
TEST_PROGRESS = re.compile(r"^[\u200b\s]*(?:[◇✔✘] (?:Test|Suite) |Test (?:Case|Suite) ')", re.M)


def say(line):
    print(f"test-unit-watch: {line}", flush=True)


def run(command, limit=PROBE_LIMIT):
    return bounded_run.run(command, limit)


def start_time(pid):
    """When the process with that pid started, as ps says it; None when ps can't tell."""
    out = run(["ps", "-o", "lstart=", "-p", str(pid)])
    return (out.strip() or None) if out is not None else None


def state(pid, started):
    """"gone" (ended, a zombie, or another process with its pid), "running", or "unknown" (ps hung or failed)."""
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return "gone"
    except PermissionError:
        pass
    out = run(["ps", "-o", "stat=,lstart=", "-p", str(pid)])
    if out is None or not out.strip():  # kill found the pid, so ps answering nothing means ps failed
        return "unknown"
    stat, _, lstart = out.strip().partition(" ")
    if stat.startswith("Z") or (started is not None and lstart.strip() != started):
        return "gone"
    return "running"


class Log:
    """The log read as it grows: when it last grew and, once tests run, when a test last started or ended."""

    def __init__(self, path, now):
        self.path, self.offset, self.grew, self.moved, self.testing = path, 0, now, now, False
        self.partial = b""  # a line still being written, read again with the rest of it

    def read(self, now):
        try:
            with open(self.path, "rb") as file:
                file.seek(self.offset)
                new = file.read()
        except OSError:
            return
        if not new:
            return
        self.offset += len(new)
        self.grew = now
        lines, _, self.partial = (self.partial + new).rpartition(b"\n")
        if TEST_PROGRESS.search(lines.decode("utf-8", errors="replace")):
            self.testing, self.moved = True, now

    def idle(self, now):
        return int(max(now - self.grew, now - self.moved if self.testing else 0))


def last_started(log):
    """The last suite and test the log says started."""
    suite = test = None
    try:
        with open(log, errors="replace") as file:
            for line in file:
                suite_match, test_match = SUITE_STARTED.match(line), TEST_STARTED.match(line)
                if suite_match:
                    suite = suite_match.group(1)
                elif test_match:
                    test = test_match.group(1)
    except OSError:
        pass
    return suite, test


# What Swift Testing and XCTest say at the end of a run, and XCTest of a suite that failed.
RUN_ENDED = re.compile(r"^[\u200b\s]*(✔|✘) Test run with \d+ tests? .*(?:passed|failed) after ", re.M)
SUITE_FAILED = re.compile(r"^Test Suite '.*' failed at ", re.M)


def outcome(log):
    """What a run that has to be stopped came to, in words."""
    try:
        with open(log, errors="replace") as file:
            text = file.read()
    except OSError:
        text = ""
    ends = RUN_ENDED.findall(text)
    if ends and ends[-1] == "✔" and not SUITE_FAILED.search(text):
        return "all tests passed, xcodebuild did not return"
    return "the tests had ended, xcodebuild did not return" if ends else "stopped before its tests had ended"


def simulator_processes(udid):
    """Every process running from this simulator's folder, as ps lines (pid, rss KB, %cpu, elapsed, command)."""
    out = run(["ps", "-axww", "-o", "pid=,rss=,pcpu=,etime=,command="]) or ""
    return [line.strip() for line in out.splitlines() if f"/Devices/{udid}/" in line]


def main_thread(sample_text):
    """The main thread's call graph from `sample`'s output, cut to MAIN_THREAD_LINES lines."""
    lines = sample_text.splitlines()
    for index, line in enumerate(lines):
        if "Thread_" in line and ("main-thread" in line or "DispatchQueue_1" in line):
            block = [line]
            for following in lines[index + 1:]:
                if re.match(r"^\s{4}\d+ Thread_", following) or not following.strip():
                    break
                block.append(following)
            return block[:MAIN_THREAD_LINES]
    return []


def report(log, udid, app, path, idle, reason):
    """Writes section after section, so what hangs costs only itself and what comes after it."""
    suite, test = last_started(log)

    def probe(command, lines=None):
        out = run(command)
        if not out:
            return f"({command[0]} hung or failed)"
        return "\n".join(out.strip().splitlines()[:lines])

    with open(path, "a") as file:
        def write(*lines):
            file.write("\n".join(lines) + "\n")
            file.flush()

        write(f"== {time.strftime('%Y-%m-%d %H:%M:%S %Z')}: {reason}; idle for {idle} s",
              f"last suite started: {suite or 'none'}", f"last test started: {test or 'none'}")
        say(f"{app}: {reason}; idle for {idle} s; last test started: {test or 'none'}; report: {path}")
        write("== load", probe(["uptime"]))
        processes = simulator_processes(udid)
        write("== processes of the simulator (pid, rss KB, %cpu, elapsed, command)", *processes)
        app_pid = next((line.split(None, 1)[0] for line in processes if f"/{app}.app/{app}" in line), None)
        sample_text = ""
        if app_pid is not None:
            sample_file = f"{path}.sample-{app_pid}.txt"
            run(["sample", app_pid, str(SAMPLE_SECONDS), "-mayDie", "-file", sample_file], limit=SAMPLE_LIMIT)
            try:
                with open(sample_file, errors="replace") as sampled:
                    sample_text = sampled.read()
            except OSError:
                pass
        write(f"== sample of the app ({app_pid or 'no app process'})", sample_text.strip() or "(none)")
        for line in main_thread(sample_text):
            say(line)
        write("== swap", probe(["sysctl", "vm.swapusage"]))
        write("== memory", probe(["vm_stat"]))
        write("== top processes by cpu", probe(["ps", "-axr", "-o", "pid,rss,pcpu,comm"], 13))
        write("== top processes by memory", probe(["ps", "-axm", "-o", "pid,rss,pcpu,comm"], 13), "")


def bounded_report(*arguments, limit=None):
    """A report in at most `limit` seconds (REPORT_LIMIT without one): one that hangs or fails says so and never keeps
    the run from being stopped."""
    limit = REPORT_LIMIT if limit is None else limit

    def write():
        try:
            report(*arguments)
        except Exception as error:  # noqa: BLE001 (whatever went wrong, the stop must still come)
            say(f"no report: {error!r}")

    writer = threading.Thread(target=write, daemon=True)
    writer.start()
    writer.join(limit)
    if writer.is_alive():
        say(f"the report took more than {limit:.0f} s; going on without the rest of it")


def stop(pid, started, log, udid):
    """Stops xcodebuild while it is still the process being watched; True when it sent a signal."""
    signalled, words = False, outcome(log)
    for sig, wait in ((signal.SIGTERM, TERM_WAIT), (signal.SIGKILL, KILL_WAIT)):
        if state(pid, started) == "gone":
            break
        if not signalled:
            with open(f"{log}.stopped", "w") as file:  # before any signal
                file.write(f"{words}\n")
        try:
            os.kill(pid, sig)
            signalled = True
        except ProcessLookupError:
            break
        deadline = time.monotonic() + wait
        while time.monotonic() < deadline and state(pid, started) != "gone":
            time.sleep(1)
    if signalled:
        say(f"{words}: stopped xcodebuild {pid}; shutting down simulator {udid}")
        run(["xcrun", "simctl", "shutdown", udid], limit=SHUTDOWN_LIMIT)
    return signalled


def watch(pid, log_path, udid, app, path, left):
    started_at = start_time(pid)
    begun = time.monotonic()
    log, reported = Log(log_path, begun), False
    while True:
        time.sleep(POLL)
        if state(pid, started_at) == "gone":  # also when it ended during the sleep: nothing to stop
            return
        now = time.monotonic()
        log.read(now)
        idle = log.idle(now)
        if idle < REPORT_AFTER:
            reported = False
        out_of_time = now - begun >= left
        if idle >= STOP_AFTER or out_of_time:
            if not reported:
                bounded_report(log_path, udid, app, path, idle, "out of time for this job" if out_of_time else "stopping")
            stop(pid, started_at, log_path, udid)
            return
        if idle >= REPORT_AFTER and not reported:
            bounded_report(log_path, udid, app, path, idle, "idle", limit=min(REPORT_LIMIT, begun + left - now))
            reported = True


def main():
    global POLL, REPORT_AFTER, STOP_AFTER
    if len(sys.argv) != 7:
        sys.exit(__doc__)
    pid, log, udid, app, path, left = sys.argv[1:7]
    if not re.fullmatch(r"[0-9A-F-]{36}", udid):
        sys.exit(f"test-unit-watch: not a simulator udid: {udid}")
    times = os.environ.get("TEST_UNIT_WATCH_TIMES")
    if times:
        POLL, REPORT_AFTER, STOP_AFTER = (float(value) for value in times.split(","))
    watch(int(pid), log, udid, app, path, int(left))


if __name__ == "__main__":
    main()
