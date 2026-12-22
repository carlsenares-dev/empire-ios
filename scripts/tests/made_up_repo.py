"""A made-up copy of the repo's test runner for the script tests: scripts/ as it is, with made-up xcrun, xcodebuild
and killall in place of the simulator, the build and what ends a simulator."""
import json
import os
import pathlib
import shutil
import subprocess
import textwrap

SCRIPTS = pathlib.Path(__file__).resolve().parent.parent
UDID = "00000000-0000-0000-0000-00000000ABCD"                                   # the one a run creates
IMAGE_UDID = "00000000-0000-0000-0000-0000000027A2"                             # the one a hosted machine's image has


def runtime(version, identifier=None, devices=("iPhone 17",)):
    return {"identifier": identifier or f"iOS-{version}", "isAvailable": True, "version": version, "name": f"iOS {version}",
            "supportedDeviceTypes": [{"name": device} for device in devices]}


# What a hosted machine has: 27.2 twice, one of them for another device only.
SIMULATORS = {
    "runtimes": [runtime("27.0"), runtime("27.2", "iOS-27.2-other", ["iPhone Duo"]), runtime("27.2")],
    "devices": {"iOS-27.0": [{"name": "iPhone 17", "udid": "of-27.0", "isAvailable": True}],
                "iOS-27.2-other": [{"name": "iPhone Duo", "udid": "duo", "isAvailable": True}],
                "iOS-27.2": [{"name": "iPhone 17e", "udid": "17e", "isAvailable": True},
                             {"name": "iPhone 17", "udid": IMAGE_UDID, "isAvailable": True}]}}


class Repo:
    """`tests`: what the made-up xcodebuild does (bash) when it is asked to run tests; `shutdown`: what the made-up
    simctl does when it is asked to shut the simulator down; `delete`: when it is asked to delete it; `boot`: when it is
    asked to boot it. `calls` lists what was started, in order."""

    def __init__(self, folder, tests="", shutdown=":", delete=":", boot=":"):
        self.root, self.log = folder / "repo", folder / "calls"
        shutil.copytree(SCRIPTS, self.root / "scripts", ignore=shutil.ignore_patterns("tests", "__pycache__"))
        tools = folder / "bin"
        tools.mkdir()
        passed = json.dumps({"testFailures": [], "totalTestCount": 3, "skippedTests": 0, "failedTests": 0,
                             "result": "Passed", "startTime": 0, "finishTime": 1})
        (tools / "xcrun").write_text(textwrap.dedent(f"""\
            #!/bin/bash
            echo "$1 $2" >> '{self.log}'
            case "$1 $2" in
              "simctl list") echo '{json.dumps(SIMULATORS)}' ;;
              "--sdk iphonesimulator") echo 27.2 ;;
              "simctl create") echo {UDID} ;;
              "simctl shutdown") {shutdown} ;;
              "simctl delete") {delete} ;;
              "simctl bootstatus") {boot} ;;
              "xcresulttool get") if [ "$4" = summary ]; then echo '{passed}'; else echo '{{"testNodes": []}}'; fi ;;
              *) exit 1 ;;
            esac
            """))
        (tools / "xcodebuild").write_text(
            f"#!/bin/bash\necho \"xcodebuild $*\" >> '{self.log}'\n"
            f"if [ \"$1\" = build-for-testing ]; then exit \"${{MADE_UP_BUILD_STATUS:-0}}\"; fi\n{textwrap.dedent(tests)}")
        (tools / "killall").write_text(f"#!/bin/bash\necho \"killall $*\" >> '{self.log}'\n")
        for tool in tools.iterdir():
            tool.chmod(0o755)
        # The watcher looks often, so a run that has ended is seen at once.
        self.environment = {**{key: value for key, value in os.environ.items() if key != "GITHUB_ACTIONS"}, "PATH": f"{tools}:{os.environ['PATH']}", "TEST_UNIT_WATCH_TIMES": "0.1,60,120"}

    def run(self, *arguments, **environment):
        """test-unit.sh with these arguments; `calls` is then what this run started."""
        self.log.unlink(missing_ok=True)
        return subprocess.run(["bash", str(self.root / "scripts" / "test-unit.sh"), *arguments],
                              env={**self.environment, **environment}, capture_output=True, text=True, timeout=120)

    @property
    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []
