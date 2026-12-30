#!/usr/bin/env bash
# Stops unless the APK is a build for measuring (com.yusal.app.perf), so that
# no benchmark can replace or uninstall the real app and the designs in it.
set -euo pipefail
apk="${1:?usage: scripts/perf_id.sh <apk>}"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
aapt=$(ls -d "$sdk"/build-tools/*/aapt2 | tail -1)
id=$("$aapt" dump packagename "$apk")
if [ "$id" != com.yusal.app.perf ]; then
  echo "$apk is $id, not com.yusal.app.perf: not run." >&2
  exit 1
fi
