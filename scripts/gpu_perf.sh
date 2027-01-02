#!/usr/bin/env bash
# What turning a house in 3D costs an Android phone's GPU:
#
#   scripts/gpu_perf.sh <device id> [part of a scenario's name]
#
# The GPU's own clock is read from the system trace: how long it worked for
# this app and at what speed, so the figures are cycles and not only
# milliseconds, which change as the phone speeds its GPU up and down.
# The app measured is one of its own (com.yusal.app.bench), removed after.
set -euo pipefail
cd "$(dirname "$0")/.."
id="${1:?usage: scripts/gpu_perf.sh <device id> [scenario]}"
only="${2:-}"
app=com.yusal.app.bench
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
adb() { command "$sdk/platform-tools/adb" -s "$id" "$@"; }
out=build/gpu_perf
mkdir -p "$out"

if [ -z "${NO_BUILD:-}" ]; then
  ORG_GRADLE_PROJECT_yusalPerfApp=bench flutter build apk --profile \
    --target-platform android-arm64 --target=test/perf/orbit_gpu_bench.dart \
    --dart-define=BENCH_ONLY="$only"
  cp build/app/outputs/flutter-apk/app-profile.apk "$out/bench.apk"
fi
aapt=$(ls -d "$sdk"/build-tools/*/aapt2 | tail -1)
[ "$("$aapt" dump packagename "$out/bench.apk")" = "$app" ] || {
  echo "$out/bench.apk is not $app: not run." >&2
  exit 1
}
trap 'adb uninstall $app >/dev/null 2>&1 || true' EXIT
adb install -r "$out/bench.apk" >/dev/null

adb logcat -c
adb shell perfetto --detach=gpu_perf -o /data/misc/perfetto-traces/gpu_perf -c - --txt >/dev/null <<'C'
buffers { size_kb: 65536 fill_policy: RING_BUFFER }
data_sources { config { name: "linux.ftrace" ftrace_config {
  ftrace_events: "power/gpu_work_period"
  ftrace_events: "power/gpu_frequency"
} } }
data_sources { config { name: "android.packages_list" } }
duration_ms: 600000
write_into_file: true
file_write_period_ms: 5000
flush_period_ms: 5000
C
adb shell am start -W -n "$app/com.yusal.app.MainActivity" >/dev/null
for _ in $(seq 1 180); do
  sleep 2
  if adb logcat -d -s flutter | grep -q "BENCH done"; then break; fi
done
adb shell perfetto --attach=gpu_perf --stop
adb exec-out cat /data/misc/perfetto-traces/gpu_perf >"$out/trace"
adb logcat -d -v monotonic -v nsec -s flutter >"$out/log.txt"
grep -E "BENCH (screen|cpu|done)" "$out/log.txt" | sed 's/.*BENCH //'
adb shell dumpsys thermalservice | grep -m1 "Thermal Status"
python3 scripts/gpu_perf.py "$out"
