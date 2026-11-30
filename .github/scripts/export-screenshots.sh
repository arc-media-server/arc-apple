#!/bin/bash
# Exports the walk-throughs' screenshots (walk.xcresult: the Apple TV's; walk-iphone.xcresult: the
# iPhone's; walk-ipad.xcresult: the iPad's) to screenshots/, with each walk's summary, the stand-in's log and any crash reports.
# Used by the Build and Screenshots workflows.
mkdir -p screenshots
if [ -d walk.xcresult ]; then
  xcrun xcresulttool export attachments --path walk.xcresult --output-path screenshots || true
fi
for device in iphone ipad; do
  if [ -d "walk-$device.xcresult" ]; then
    mkdir -p "screenshots/$device"
    xcrun xcresulttool export attachments --path "walk-$device.xcresult" --output-path "screenshots/$device" || true
  fi
done
# Why a walk failed, in words: each failed check's message.
for r in walk walk-iphone walk-ipad; do
  [ -d "$r.xcresult" ] && xcrun xcresulttool get test-results summary --path "$r.xcresult" --compact > "screenshots/$r-summary.json" 2>/dev/null || true
done
cp standin.log screenshots/ 2>/dev/null || true
# The app's crash reports from the simulator, if it crashed.
find ~/Library/Logs/DiagnosticReports -name 'Arc*' -newer standin.log -exec cp {} screenshots/ \; 2>/dev/null || true
ls screenshots
