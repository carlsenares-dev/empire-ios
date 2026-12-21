"""Commands that can't hold up their caller, for the scripts that run on a starved machine."""
import subprocess


def run(command, limit):
    """A command's output, or None when it hung past `limit` seconds or couldn't start.

    A command past its limit is killed and left behind, not waited for: stuck in the kernel it only goes once it comes
    out of there, and `subprocess.run(timeout=...)` would wait for that without a limit."""
    try:
        child = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 text=True, errors="replace")
    except OSError:
        return None
    try:
        return child.communicate(timeout=limit)[0]
    except subprocess.TimeoutExpired:
        child.kill()
        return None
