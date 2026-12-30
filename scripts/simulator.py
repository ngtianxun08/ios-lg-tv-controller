"""Creates a simulator with a large or a small screen, starts it and prints its ID."""

import json
import subprocess
import sys

SCREENS = {
    "large": ["iPhone 18 Pro Max", "iPhone 17 Pro Max", "iPhone 16 Pro Max"],
    "small": ["iPhone SE (3rd generation)", "iPhone 13 mini", "iPhone 17e", "iPhone 16e"],
}


def simctl(*arguments):
    return subprocess.run(["xcrun", "simctl", *arguments], capture_output=True, text=True)


runtimes = json.loads(simctl("list", "runtimes", "-j").stdout)["runtimes"]
runtimes = [r for r in runtimes if r["platform"] == "iOS" and r["isAvailable"]]
runtimes.sort(key=lambda r: [int(part) for part in r["version"].split(".")], reverse=True)

for runtime in runtimes:
    supported = {d["name"]: d["identifier"] for d in runtime["supportedDeviceTypes"]}
    for name in SCREENS[sys.argv[1]]:
        if name in supported:
            created = simctl("create", f"Test {name}", supported[name], runtime["identifier"])
            if created.returncode == 0:
                print(f"Using {name} with iOS {runtime['version']}", file=sys.stderr)
                identifier = created.stdout.strip()
                simctl("boot", identifier)
                print(identifier)
                sys.exit()
sys.exit("No suitable simulator")
