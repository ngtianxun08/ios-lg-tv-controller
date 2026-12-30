"""Copies the screenshots out of a test result, named after what they show."""

import json
import pathlib
import subprocess
import sys

result, output = sys.argv[1], pathlib.Path(sys.argv[2])
subprocess.run(
    ["xcrun", "xcresulttool", "export", "attachments", "--path", result, "--output-path", output], check=True)
manifest = output / "manifest.json"
for test in json.loads(manifest.read_text()):
    for attachment in test["attachments"]:
        file = output / attachment["exportedFileName"]
        # The suggested name ends in a counter and an ID: "04 Pad_0_1A2B....png"
        name = attachment["suggestedHumanReadableName"].rsplit("_", 2)[0]
        file.rename(output / (name + file.suffix))
manifest.unlink()
