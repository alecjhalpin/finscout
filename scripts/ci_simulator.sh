#!/bin/bash
# Builds the app, runs the UI tests on one simulator and exports screenshots. Usage: scripts/ci_simulator.sh small|large [tours|flows]
# "tours" and "flows" split the large set in two, so two machines can run it at once. Together they are the full set.
set -uo pipefail
cd "$(dirname "$0")/.."
size="${1:-large}"
part="${2:-all}"
mkdir -p build/screenshots
entry="$(python3 scripts/pick_simulators.py "$size")" || exit 1
udid="${entry%%|*}"; name="${entry#*|}"
echo "== $name ($udid)"
# The large phone runs on Georgia time. The small one stays on UTC, so mistakes with time zones still show.
[ "$size" = large ] && [ -n "${CI:-}" ] && sudo systemsetup -settimezone America/New_York > /dev/null 2>&1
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
only=(-skip-testing:FinScoutUITests/ScreenshotTests/testRealAppAndLiveAccess -skip-testing:FinScoutUITests/ScreenshotTests/testStreetImageryCoverage)
tests=FinScoutUITests/ScreenshotTests
case "$part" in
  tours) only=(-only-testing:$tests/testTourLight -only-testing:$tests/testTourDark -only-testing:$tests/testTourLargeText) ;;
  flows) only+=(-skip-testing:$tests/testTourLight -skip-testing:$tests/testTourDark -skip-testing:$tests/testTourLargeText) ;;
esac
if [ "$size" = small ]; then only=(-only-testing:FinScoutUITests/ScreenshotTests/testTourLight -only-testing:FinScoutUITests/ScreenshotTests/testTourLargeText -only-testing:FinScoutUITests/ScreenshotTests/testCatchFlow); fi
# A manual run may leave out tests that already passed. A push always runs everything.
for t in ${SKIP_TESTS:-}; do [[ "$t" =~ ^test[A-Za-z]+$ ]] && only+=("-skip-testing:$tests/$t"); done
xcodebuild test-without-building -project FinScout.xcodeproj -scheme FinScout -destination "id=$udid" -derivedDataPath build/dd \
  -parallel-testing-enabled NO -test-timeouts-enabled YES -default-test-execution-time-allowance 240 -maximum-test-execution-time-allowance 300 \
  ${only[@]+"${only[@]}"} -resultBundlePath build/run.xcresult > build/test.log 2>&1
status=$?
grep -E "error:|Test Case.*(passed|failed)|Executed|TEST |LIVE ACCESS" build/test.log | tail -80
xcrun xcresulttool export attachments --path build/run.xcresult --output-path build/screenshots || true
# If the filter fails, publish nothing.
python3 scripts/name_screenshots.py build/screenshots || { echo "error: screenshot filter failed"; rm -rf build/screenshots; status=1; }
# The live test runs alone. Its full log and result stay on the runner, because they can hold Georgia DNR data.
if [ "$size" = large ] && [ "$part" != tours ]; then
  live_dir="${RUNNER_TEMP:-$(mktemp -d)}"
  xcodebuild test-without-building -project FinScout.xcodeproj -scheme FinScout -destination "id=$udid" -derivedDataPath build/dd \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 300 \
    -only-testing:FinScoutUITests/ScreenshotTests/testRealAppAndLiveAccess -only-testing:FinScoutUITests/ScreenshotTests/testStreetImageryCoverage -resultBundlePath "$live_dir/live.xcresult" > "$live_dir/live.txt" 2>&1
  live=$?
  grep -oE "Test Case.*(passed|failed)|LIVE ACCESS: [0-9]+ places|STREET IMAGERY: done: [0-9a-z, ]+|REAL STEP: [a-z0-9 ]+|exceeded execution time allowance[a-z0-9 ]*|Restarting after unexpected exit|crashed|REAL PROFILE: [a-z0-9= ]+|missing: [a-z ]+|ScreenshotTests.swift:[0-9]+: error" "$live_dir/live.txt"
  echo "Live access test exit code: $live (full log is kept out of the artifacts on purpose)"
  if [ $live -ne 0 ]; then status=$live; fi
fi
date
exit $status
