#!/usr/bin/env bash
# Generates the Xcode project and runs the test plan on an iOS simulator.
# Used both locally and in CI. Override the simulator with SIMULATOR_ID=<udid>.
set -euo pipefail

cd "$(dirname "$0")/.."

BUILD_DIR="build"
RESULT_BUNDLE="$BUILD_DIR/TestResults.xcresult"

xcodegen generate --quiet

if [[ -z "${SIMULATOR_ID:-}" ]]; then
  # Pick an available iPhone on the newest installed iOS runtime.
  SIMULATOR_ID=$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    match = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return tuple(map(int, match.groups())) if match else None
runtimes = sorted((r for r in devices if version(r)), key=version, reverse=True)
for runtime in runtimes:
    iphones = [d for d in devices[runtime] if d["name"].startswith("iPhone")]
    if iphones:
        print(iphones[0]["udid"])
        break
')
fi

if [[ -z "$SIMULATOR_ID" ]]; then
  echo "error: no available iPhone simulator found" >&2
  exit 1
fi

echo "Using simulator: $(xcrun simctl list devices | grep "$SIMULATOR_ID" | sed 's/^ *//')"

mkdir -p "$BUILD_DIR"
rm -rf "$RESULT_BUNDLE"

xcodebuild test \
  -scheme FamilyLedger \
  -destination "id=$SIMULATOR_ID" \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  -resultBundlePath "$RESULT_BUNDLE" \
  -quiet
