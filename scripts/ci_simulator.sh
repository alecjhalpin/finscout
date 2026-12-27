#!/bin/bash
# Builds the app, runs the UI tests and exports screenshots. Usage: scripts/ci_simulator.sh [device name ...]
set -uo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/screenshots
devices=("$@")
if [ ${#devices[@]} -eq 0 ]; then
  # First available small and large iPhone on this machine.
  while IFS= read -r d; do devices+=("$d"); done < <(python3 scripts/pick_simulators.py)
fi
xcodebuild build-for-testing -project FinScout.xcodeproj -scheme FinScout -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO > build/build.log 2>&1
code=$?
grep -E "(error|warning): " build/build.log | sort -u | head -80
if [ $code -ne 0 ]; then tail -30 build/build.log; exit $code; fi
status=0
n=0
for entry in "${devices[@]}"; do
  n=$((n+1)); udid="${entry%%|*}"; name="${entry#*|}"
  echo "== $name ($udid)"
  xcodebuild test-without-building -project FinScout.xcodeproj -scheme FinScout -destination "id=$udid" \
    -derivedDataPath build/dd -resultBundlePath "build/run$n.xcresult" > "build/test$n.log" 2>&1 || status=1
  grep -E "error:|Test Case.*(passed|failed)|Executed|TEST |LIVE ACCESS|XCTAssert" "build/test$n.log" | tail -80
  out="build/screenshots/${name// /-}"; mkdir -p "$out"
  xcrun xcresulttool export attachments --path "build/run$n.xcresult" --output-path "$out" || true
  python3 scripts/name_screenshots.py "$out" || true
done
exit $status
