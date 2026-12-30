"""Writes the file AltStore and SideStore read to install and update the app.

Everything about the app comes from the built app itself: AltStore refuses to
install an app whose version or permissions differ from what its source says.
"""

import datetime
import json
import pathlib
import plistlib
import sys

app, ipa, download_url, repository, commit = sys.argv[1:]
info = plistlib.loads((pathlib.Path(app) / "Info.plist").read_bytes())
icon = f"https://raw.githubusercontent.com/{repository}/{commit}/AirRemote/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

source = {
    "name": info["CFBundleDisplayName"],
    "iconURL": icon,
    "website": f"https://github.com/{repository}",
    "tintColor": "#6E6FA8",
    "apps": [
        {
            "name": info["CFBundleDisplayName"],
            "bundleIdentifier": info["CFBundleIdentifier"],
            "developerName": repository.split("/")[0],
            "subtitle": "Remote control for LG TVs",
            "localizedDescription": "Control your LG webOS TV over Wi-Fi: air mouse, touchpad, remote keys, "
            "keyboard, apps, inputs and voice.",
            "iconURL": icon,
            "tintColor": "#6E6FA8",
            "category": "utilities",
            "versions": [
                {
                    "version": info["CFBundleShortVersionString"],
                    "buildVersion": info["CFBundleVersion"],
                    "date": now,
                    "downloadURL": download_url,
                    "size": pathlib.Path(ipa).stat().st_size,
                    "minOSVersion": info["MinimumOSVersion"],
                }
            ],
            "appPermissions": {
                "entitlements": [],
                "privacy": {key: text for key, text in sorted(info.items()) if key.endswith("UsageDescription")},
            },
        }
    ],
    "news": [],
}
json.dump(source, sys.stdout, indent=2)
print()
