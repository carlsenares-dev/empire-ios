"""Boot a new simulator and give the machine time to calm down before the tests start (test-unit.sh --ci).

    test-unit-boot.py <simulator udid> <seconds it may take in all>

A simulator's first boot starts dozens of the system's own apps and widgets at once. On a hosted runner that is far more
than its processors and memory can take, and tests started into it stand still for minutes. So: boot, wait until the
simulator says it has booted, then until the processors have been mostly idle for a while. It reads how idle they are
now, as the load average stays high for minutes after the work has ended.

It only waits: whatever hangs or never settles, it ends in time and says so, and the tests start anyway."""
import re
import sys
import time

from bounded_run import run

IDLE_PERCENT = 50
QUIET_LOOKS = 3                   # looks in a row
LOOK_SECONDS = 5


def idle_percent(limit):
    """How idle the processors were over the last LOOK_SECONDS, from iostat's second line; None when it can't tell."""
    out = run(["iostat", "-n", "0", "-c", "2", "-w", str(LOOK_SECONDS)], min(LOOK_SECONDS + 15, limit))
    lines = (out or "").strip().splitlines()
    if len(lines) < 4 or not re.match(r"\s*\d+\s+\d+\s+\d+\s", lines[-1]):          # two headings, two looks
        return None
    return int(lines[-1].split()[2])


def settle(deadline):
    """Waits until the processors have been mostly idle for QUIET_LOOKS looks; False when the time ran out first."""
    quiet = 0
    while time.monotonic() < deadline:
        began = time.monotonic()
        idle = idle_percent(deadline - began)
        quiet = quiet + 1 if idle is not None and idle >= IDLE_PERCENT else 0
        if quiet == QUIET_LOOKS:
            return True
        if idle is None:
            time.sleep(max(0, min(began + LOOK_SECONDS, deadline) - time.monotonic()))
    return False


def main(udid, limit):
    began = time.monotonic()
    deadline = began + limit
    booted = run(["xcrun", "simctl", "bootstatus", udid, "-b"], limit, check=True) is not None
    boot_seconds = time.monotonic() - began
    settled = settle(deadline)
    print(f"test-unit-boot: {'booted' if booted else 'not booted'} after {boot_seconds:.0f} s, "
          f"{'quiet' if settled else 'still busy'} after {time.monotonic() - began:.0f} s", flush=True)


if __name__ == "__main__":
    main(sys.argv[1], float(sys.argv[2]))
