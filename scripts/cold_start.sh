#!/usr/bin/env bash
# Measures Android cold start: Android's own TotalTime (`am start -W`, launch
# to first frame on screen), over many launches, app data kept.
#
#   scripts/cold_start.sh                    # 20 launches of the installed app
#   scripts/cold_start.sh 30                 # 30 launches
#   scripts/cold_start.sh 20 old.apk new.apk # alternate two builds, 20 pairs
#
# One phone plugged in (or ANDROID_SERIAL set). The first launch after an
# install is thrown away: it compiles shaders and fills caches once.
# Release builds only: a debug build's start says nothing.
set -euo pipefail

runs=${1:-20}
shift || true
pkg=${PKG:-com.yusal.app}
activity=$pkg/com.yusal.app.MainActivity

launch() {
  adb shell am force-stop $pkg
  # Let the phone settle, so one launch doesn't slow the next.
  sleep 3
  adb shell am start -W -n $activity |
    awk -F': ' '/TotalTime/ { gsub("\r", "", $2); print $2 }'
  sleep 4
}

median() { sort -n | awk '{ a[NR] = $1 } END { m = int((NR + 1) / 2); print (NR % 2 ? a[m] : int((a[m] + a[m + 1]) / 2)) }'; }

install() {
  adb install -r "$1" >/dev/null
  launch >/dev/null # warm-up, not counted
}

adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard 2>/dev/null || true

if [[ $# -eq 0 ]]; then
  launch >/dev/null
  times=()
  for ((i = 1; i <= runs; i++)); do
    t=$(launch)
    times+=("$t")
    echo "run $i: $t ms"
  done
  echo "median: $(printf '%s\n' "${times[@]}" | median) ms over $runs launches"
  exit
fi

# Two builds, installed in turn, so the phone's temperature and background
# work weigh on both the same. (No associative arrays: macOS ships bash 3.2.)
[[ $# -eq 2 ]] || { echo "Give two APKs to compare." >&2; exit 2; }
old_times=()
new_times=()
for ((i = 1; i <= runs; i++)); do
  install "$1"
  t=$(launch); old_times+=("$t"); echo "pair $i $(basename "$1"): $t ms"
  install "$2"
  t=$(launch); new_times+=("$t"); echo "pair $i $(basename "$2"): $t ms"
done
echo "$(basename "$1") median: $(printf '%s\n' "${old_times[@]}" | median) ms"
echo "$(basename "$2") median: $(printf '%s\n' "${new_times[@]}" | median) ms"
