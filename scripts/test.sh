#!/bin/bash
# Runs a group of tests that was built before: test.sh <simulator ID> AirRemoteTests|AirRemoteUITests
# Leaves the full log in build/logs and the result bundle in build.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/logs
log="build/logs/$2.log"

# Everything is slow until the simulator has settled, and tests would time out.
xcrun simctl bootstatus "$1" -b > /dev/null

# A test that is stuck ends after its time allowance. Collecting diagnostics of the
# whole simulator after a failure would take longer than all tests together.
NSUnbufferedIO=YES xcodebuild test-without-building -project AirRemote.xcodeproj -scheme AirRemote \
  -destination "id=$1" -derivedDataPath build/DerivedData \
  -only-testing "$2" -parallel-testing-enabled NO -resultBundlePath "build/$2.xcresult" -collect-test-diagnostics never \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 240 \
  -maximum-test-execution-time-allowance 240 2>&1 \
  | tee "$log" | grep --line-buffered -E '^(Test|✔|✘|↳|.*error:|\*\*)' \
  || { tail -60 "$log"; exit 1; }
