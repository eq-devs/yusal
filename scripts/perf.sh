#!/usr/bin/env bash
# Runs the benchmarks on a device and keeps the numbers in docs/perf/, with
# the device's name and the date:
#
#   scripts/perf.sh <device id>
#   PERF_TARGET=integration_test/<other>_test.dart scripts/perf.sh <device id>
#
# A phone runs in profile mode. The iOS Simulator has no profile mode: it
# runs debug code on the computer's processor, and its file says so. Such
# numbers are read only against others from the same simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
id="${1:?usage: scripts/perf.sh <device id>}"

sim=$(xcrun simctl list devices 2>/dev/null | grep -F "($id)" | sed -E 's/^ *//; s/ \(.*//' || true)
if [ -n "$sim" ]; then
  mode=--debug
  name="$sim (iOS Simulator on $(sysctl -n machdep.cpu.brand_string), macOS $(sw_vers -productVersion))"
  note="Simulator, debug mode. Not what a phone does."
  slug="simulator-$sim"
else
  mode=--profile
  name=$(flutter devices --machine | python3 -c "
import json, sys
print(next(d['name'] + ', ' + d['sdk'] for d in json.load(sys.stdin) if d['id'] == sys.argv[1]))" "$id")
  note="Device, profile mode."
  slug="$name"
fi
slug=$(echo "$slug" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g')
out="docs/perf/$(date +%F)-$slug.json"

export PERF_OUT="$out" PERF_DEVICE="$name" PERF_NOTE="$note"
driver=test_driver/perf_driver.dart
target=${PERF_TARGET:-integration_test/perf_baseline_test.dart}

# `flutter drive` uninstalls an app when it ends, with every design kept in it,
# and picks which one before it builds: left to itself that is the real app,
# whatever id the build gets.
if [ -n "$sim" ]; then
  if xcrun simctl get_app_container "$id" com.yusal.client >/dev/null 2>&1; then
    echo "The app is on this simulator and would be removed with its designs: not run." >&2
    exit 1
  fi
  flutter drive "$mode" -d "$id" --driver="$driver" --target="$target"
  echo "wrote $out"
  exit
fi

# Asked of flutter, not of adb: flutter reaches a phone with its own adb even
# where none is on the PATH.
platform=$(flutter devices --machine | python3 -c "
import json, sys
print(next(d['targetPlatform'] for d in json.load(sys.stdin) if d['id'] == sys.argv[1]))" "$id")
case "$platform" in
  android*) ;;
  *)
    echo "$id is $platform: only Android has a build for measuring, and any other would remove the real app. Not run." >&2
    exit 1
    ;;
esac

# On Android the build comes first, under an id of its own, is checked, and is
# handed over ready made.
ORG_GRADLE_PROJECT_yusalPerfApp=true flutter build apk "$mode" \
  --target-platform android-arm64 --target="$target"
apk=build/app/outputs/flutter-apk/app-profile.apk
scripts/perf_id.sh "$apk"
flutter drive "$mode" -d "$id" --driver="$driver" --target="$target" \
  --use-application-binary="$apk"
echo "wrote $out"
