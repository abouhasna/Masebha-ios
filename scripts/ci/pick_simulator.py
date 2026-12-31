"""Reads `simctl list devices --json` from stdin and prints the best iPhone simulator UDID.

Prefers the newest iOS runtime not newer than the SDK, then a plain model
("iPhone 17") over Pro/Max/Plus/Duo variants, because it is closest to a typical user's phone.
With a device name as the second argument (e.g. "iPhone Duo"), only that model is used;
"Pro Max" takes the newest Pro Max (the 6.9-inch screen of the App Store screenshots).
"""
import json
import re
import sys

sdk = tuple(int(part) for part in sys.argv[1].split(".")[:2])
wanted = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else None
devices = json.load(sys.stdin)["devices"]

candidates = []
for runtime, items in devices.items():
    match = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not match:
        continue
    version = (int(match.group(1)), int(match.group(2)))
    if version > sdk:
        continue
    for device in items:
        name = device.get("name", "")
        if not device.get("isAvailable", False) or not name.startswith("iPad Air"):
            continue
        # "Pro Max": the largest iPhone of any model year (the newest one is kept below).
        if wanted == "Pro Max":
            if not name.endswith(" Pro Max"):
                continue
        elif wanted and name != wanted:
            continue
        is_plain = re.fullmatch(r"iPhone \d+", name) is not None
        candidates.append((version, is_plain, name, device["udid"]))

if not candidates:
    print(f"No available {wanted or 'iPhone'} simulator found", file=sys.stderr)
    sys.exit(1)

runtimes = sorted({c[0] for c in candidates}, reverse=True)
print("Available iOS runtimes: " + ", ".join(f"{v[0]}.{v[1]}" for v in runtimes), file=sys.stderr)

def model_year(name):
    number = re.search(r"\d+", name)
    return int(number.group()) if number else 0

if wanted == "Pro Max":
    candidates.sort(key=lambda c: (c[0], model_year(c[2])), reverse=True)
else:
    candidates.sort(key=lambda c: (c[0], c[1]), reverse=True)
version, _, name, udid = candidates[0]
print(f"Using simulator: {name} (iOS {version[0]}.{version[1]})", file=sys.stderr)
print(udid)
