"""Commands that can't hold up their caller, for the scripts that run on a starved machine.

    bounded_run.py <seconds> <command> [<argument> ...]      the command's own output and status; 124 when it hung"""
import subprocess
import sys


def run(command, limit, check=False):
    """A command's output, or None when it hung past `limit` seconds, couldn't start or, with `check`, failed.

    A command past its limit is killed and left behind, not waited for: stuck in the kernel it only goes once it comes
    out of there, and `subprocess.run(timeout=...)` would wait for that without a limit."""
    try:
        child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 text=True, errors="replace")
    except OSError:
        return None
    try:
        out = child.communicate(timeout=limit)[0]
    except subprocess.TimeoutExpired:
        child.kill()
        return None
    return None if check and child.returncode else out


def main(limit, *command):
    child = subprocess.Popen(command)
    try:
        return child.wait(float(limit))
    except subprocess.TimeoutExpired:
        child.kill()
        print(f"{' '.join(command[:3])} hung for {limit} s", file=sys.stderr)
        return 124


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
