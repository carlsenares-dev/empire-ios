"""Run test-unit.sh with one hard end over everything it does (test-unit.sh --ci starts itself through this).

    test-unit-limit.py <seconds> <command> [<argument> ...]

The watcher (test-unit-watch.py) ends a run that hangs and says why. This is the end behind it: whatever hangs, the
watcher, xcodebuild, a simctl or the shell's own cleanup, after <seconds> all of it is killed, so the steps after it still
have time to keep the logs. On GitHub it also ends the simulator, however the run ended: on a starved machine a simulator
that goes on running keeps those steps from getting anything done."""
import os
import signal
import subprocess
import sys

from bounded_run import run


def main(limit, *command):
    child = subprocess.Popen(command, start_new_session=True)                    # a process group of its own
    for sig in (signal.SIGINT, signal.SIGTERM):                                 # a cancelled job
        signal.signal(sig, lambda number, _: child.send_signal(number))
    late = False
    try:
        status = child.wait(float(limit))
        status = status if status >= 0 else 128 - status                        # as a shell says it
    except subprocess.TimeoutExpired:
        os.killpg(child.pid, signal.SIGKILL)                                    # not waited for: it may be stuck
        status, late = 124, True
    if os.environ.get("GITHUB_ACTIONS") == "true":
        run(["killall", "-9", "launchd_sim"], 15)
    if late:                                                                    # last: nobody may be reading any more
        print(f"test-unit-limit: not done after {limit} s; ended everything it started", flush=True)
    return status


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
