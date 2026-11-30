#!/bin/bash
# Walks one app in its simulator against the stand-in Arc, keeping each screen's screenshot in its
# result bundle: "tv" (the newest Apple TV 4K, walk.xcresult) or "iphone" (the newest iPhone Pro,
# walk-iphone.xcresult) or "ipad" (an iPad Pro 11-inch, walk-ipad.xcresult). Used by the Build and Screenshots workflows.
set -o pipefail
case "$1" in
  tv)
    DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
tv = [(r, x) for r, xs in d.items() if "tvOS" in r for x in xs if "4K" in x["name"]]
tv.sort(key=lambda p: p[0])
print(tv[-1][1]["udid"])')
    SCHEME=ArcTV; RESULT=walk.xcresult ;;
  iphone)
    DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
d = json.load(sys.stdin)["devices"]
ph = [(r, x) for r, xs in d.items() if "iOS" in r for x in xs
      if x["name"].startswith("iPhone") and "Pro" in x["name"] and "Max" not in x["name"]]
ph.sort(key=lambda p: (p[0], p[1]["name"]))
print(ph[-1][1]["udid"])')
    SCHEME=ArcMobile; RESULT=walk-iphone.xcresult ;;
  ipad)
    DEVICE=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
ipads = [(runtime, device) for runtime, candidates in devices.items() if "iOS" in runtime
         for device in candidates if device["name"].startswith("iPad")]
if not ipads:
    sys.exit("No available iPad simulator")
runtime, device = max(ipads, key=lambda pair: (
    tuple(int(part) for part in pair[0].split(".iOS-")[1].split("-")),
    pair[1]["name"].startswith("iPad Pro 11-inch"),
    pair[1]["name"],
))
print(device["udid"])') || exit 1
    SCHEME=ArcMobile; RESULT=walk-ipad.xcresult ;;
  *) echo "usage: walk.sh tv|iphone|ipad" >&2; exit 2 ;;
esac
echo "simulator: $DEVICE"
xcodebuild -project Arc.xcodeproj -scheme "$SCHEME" -destination "id=$DEVICE" \
  -resultBundlePath "$RESULT" -quiet test
