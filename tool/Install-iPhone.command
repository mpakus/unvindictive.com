#!/bin/zsh
# Local release install on a single paired iPhone. Never target a simulator.
set -euo pipefail
cd "${0:A:h:h}"
export PATH="/opt/homebrew/bin:$PATH"
printf '%s\n' 'Looking for a connected iPhone…'
device="$(rtk proxy xcrun xcdevice list --timeout 6 | rtk proxy python3 -c '
import json, sys
phones=[d for d in json.load(sys.stdin) if not d.get("simulator", True)
        and d.get("available") and d.get("modelCode","").startswith("iPhone")
        and d.get("platform","").endswith("iphoneos")]
if len(phones)==1:
    print(phones[0]["identifier"])
elif phones:
    print("Multiple iPhones are connected. Leave only the iPhone you want to use connected.",file=sys.stderr)
else:
    print("Unlock your iPhone, connect it to this Mac and tap Trust.",file=sys.stderr)
')"
[[ -n "$device" ]] || exit 1

if ! rtk proxy security find-identity -v -p codesigning | rtk proxy grep -E '"(Apple Development|iPhone Developer):' >/dev/null; then
  printf '%s\n' 'iOS signing is required. In Xcode, select Runner → Signing & Capabilities → Team, then run the app on your iPhone once.'
  rtk proxy open ios/Runner.xcworkspace
  exit 2
fi
printf '%s\n' 'Building and launching Unvindictive on your iPhone…'
rtk proxy flutter run --release --no-resident -d "$device"
