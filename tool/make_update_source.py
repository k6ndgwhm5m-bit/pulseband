#!/usr/bin/env python3
"""Writes the update source that SideStore and AltStore read, from a built .ipa.

    python3 -I tool/make_update_source.py Pulseband.ipa <download URL> \\
        <icon URL> source.json "What changed"

Run it on a Mac (it uses codesign). It uploads nothing. Versions already in the
source are kept below the new one. The permissions come from the .ipa itself,
because AltStore refuses an app whose source lists different ones.
"""
import datetime
import json
import os
import plistlib
import subprocess
import sys
import tempfile


def main(ipa, url, icon, out, notes):
    with tempfile.TemporaryDirectory() as tmp:
        subprocess.run(["/usr/bin/ditto", "-x", "-k", ipa, tmp], check=True)
        payload = os.path.join(tmp, "Payload")
        app = os.path.join(
            payload, next(n for n in os.listdir(payload) if n.endswith(".app")))
        bundles = [app]
        plugins = os.path.join(app, "PlugIns")
        if os.path.isdir(plugins):
            bundles += [os.path.join(plugins, n) for n in sorted(os.listdir(plugins))
                        if n.endswith(".appex")]
        rights, privacy = set(), {}
        for bundle in bundles:
            with open(os.path.join(bundle, "Info.plist"), "rb") as f:
                info = plistlib.load(f)
            if bundle == app:
                main_info = info
            privacy.update({k: v for k, v in info.items()
                            if k.endswith("UsageDescription")})
            signed = subprocess.run(
                ["/usr/bin/codesign", "-d", "--entitlements", "-", "--xml", bundle],
                check=True, capture_output=True).stdout
            if signed:
                rights.update(plistlib.loads(signed))

    version = {
        "version": main_info["CFBundleShortVersionString"],
        "buildVersion": main_info["CFBundleVersion"],
        "date": datetime.date.today().isoformat(),
        "localizedDescription": notes,
        "downloadURL": url,
        "size": os.path.getsize(ipa),
        "minOSVersion": main_info["MinimumOSVersion"],
    }
    older = []
    if os.path.exists(out):
        with open(out) as f:
            older = json.load(f)["apps"][0]["versions"]
    same = (version["version"], version["buildVersion"])
    source = {
        "name": "Pulseband",
        "apps": [{
            "name": "Pulseband",
            "bundleIdentifier": main_info["CFBundleIdentifier"],
            "developerName": "Pulseband",
            "localizedDescription":
                "Your own app for the band you wear. No account, no membership.",
            "iconURL": icon,
            "versions": [version] + [
                v for v in older if (v["version"], v["buildVersion"]) != same],
            "appPermissions": {
                "entitlements": sorted(rights),
                "privacy": dict(sorted(privacy.items())),
            },
        }],
    }
    with open(out, "w") as f:
        json.dump(source, f, indent=2, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    if len(sys.argv) != 6:
        sys.exit(__doc__)
    main(*sys.argv[1:])
