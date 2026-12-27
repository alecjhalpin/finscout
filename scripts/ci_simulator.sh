#!/bin/bash
# Builds the app, runs the UI tests on one simulator and exports screenshots. Usage: scripts/ci_simulator.sh small|large
set -uo pipefail
cd "$(dirname "$0")/.."
size="${1:-large}"
mkdir -p build/screenshots
entry="$(python3 scripts/pick_simulators.py "$size")" || exit 1
udid="${entry%%|*}"; name="${entry#*|}"
echo "== $name ($udid)"
# Boot while the build runs: a first boot can take minutes.
(xcrun simctl boot "$udid"; xcrun simctl bootstatus "$udid" -b) > build/boot.log 2>&1 &
xcodebuild build-for-testing -project FinScout.xcodeproj -scheme FinScout -destination "id=$udid" \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO > build/build.log 2>&1
code=$?
grep -E "(error|warning): " build/build.log | sort -u | head -80
if [ $code -ne 0 ]; then tail -30 build/build.log; exit $code; fi
wait
date
# The full set runs on the large phone. The small one checks layout.
only=()
if [ "$size" = small ]; then only=(-only-testing:FinScoutUITests/ScreenshotTests/testTourLight -only-testing:FinScoutUITests/ScreenshotTests/testTourLargeText -only-testing:FinScoutUITests/ScreenshotTests/testCatchFlow); fi
xcodebuild test-without-building -project FinScout.xcodeproj -scheme FinScout -destination "id=$udid" -derivedDataPath build/dd \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 300 \
  ${only[@]+"${only[@]}"} -resultBundlePath build/run.xcresult > build/test.log 2>&1
status=$?
grep -E "error:|Test Case.*(passed|failed)|Executed|TEST |LIVE ACCESS" build/test.log | tail -80
xcrun xcresulttool export attachments --path build/run.xcresult --output-path build/screenshots || true
python3 scripts/name_screenshots.py build/screenshots || true
date
exit $status
