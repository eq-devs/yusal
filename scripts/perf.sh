#!/usr/bin/env bash
# Runs the benchmarks on a device and keeps the numbers in docs/perf/, with
# the device's name and the date:
#
#   scripts/perf.sh <device id>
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

# Installs as com.yusal.app.perf: `flutter drive` uninstalls the app it ran,
# and the real one keeps designs on the phone.
ORG_GRADLE_PROJECT_yusalPerfApp=true \
  PERF_OUT="$out" PERF_DEVICE="$name" PERF_NOTE="$note" flutter drive $mode -d "$id" \
  --driver=test_driver/perf_driver.dart \
  --target=integration_test/perf_baseline_test.dart
echo "wrote $out"
