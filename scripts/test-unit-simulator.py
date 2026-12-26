"""Choose the simulator the unit tests run in; the only place that decides it (test-unit.sh).

    test-unit-simulator.py      prints "<udid>|<1 when it was created for this run, else 0>|<device and iOS version>"

On a Mac: a new iPhone 17 with iOS 27.0, so nobody's own simulator is touched.
On GitHub: the iPhone 17 the machine's image already has for the selected Xcode's own iOS version. With iOS 27.0 the hosted
machines did not get through the simulator's first start in time. Without such a device, a new one with the newest
runtime there is.
With TEST_UNIT_IOS=26, on either: a new iPhone 17 with the newest iOS 26 there is, for the oldest iOS the apps support."""
import json
import os
import subprocess
import sys
import uuid

DEVICE = "iPhone 17"
LOCAL_VERSION = (27, 0)


def output(*command):
    return subprocess.run(["xcrun", *command], stdout=subprocess.PIPE, text=True, check=True).stdout


def version(text):
    """27.0.1 -> (27, 0), as a runtime may be a fix version ahead of what is asked for."""
    return tuple(int(part) for part in (text.split(".") + ["0"])[:2])


def runtimes(found):
    """The iOS runtimes that have DEVICE, newest first (some versions exist twice, one only for another device)."""
    usable = [runtime for runtime in found["runtimes"]
              if runtime.get("isAvailable") and runtime["name"].startswith("iOS ")
              and any(kind["name"] == DEVICE for kind in runtime["supportedDeviceTypes"])]
    return sorted(usable, key=lambda runtime: (version(runtime["version"]), runtime["identifier"]), reverse=True)


def create(runtime):
    udid = output("simctl", "create", f"test-unit-{uuid.uuid4()}", DEVICE, runtime["identifier"]).strip()
    return udid, 1, f"{DEVICE}, iOS {runtime['version']}"


def choose(github, major=None):
    found = json.loads(output("simctl", "list", "-j"))
    usable = runtimes(found)
    if major:
        for runtime in usable:
            if version(runtime["version"])[0] == int(major):
                return create(runtime)
        sys.exit(f"An available iOS {major} simulator runtime is required.")
    if not github:
        for runtime in usable:
            if version(runtime["version"]) == LOCAL_VERSION:
                return create(runtime)
        sys.exit("An available iOS 27.0 simulator runtime is required.")
    wanted = version(output("--sdk", "iphonesimulator", "--show-sdk-version").strip())
    for runtime in usable:
        if version(runtime["version"]) == wanted:
            for device in found["devices"].get(runtime["identifier"], []):
                if device["name"] == DEVICE and device.get("isAvailable"):
                    return device["udid"], 0, f"{DEVICE}, iOS {runtime['version']}"
    if not usable:
        sys.exit(f"No available iOS simulator runtime has an {DEVICE}.")
    print(f"The image has no {DEVICE} with iOS {'.'.join(map(str, wanted))}; creating one with iOS {usable[0]['version']}.",
          file=sys.stderr)
    return create(usable[0])


if __name__ == "__main__":
    print(*choose(os.environ.get("GITHUB_ACTIONS") == "true", os.environ.get("TEST_UNIT_IOS")), sep="|")
