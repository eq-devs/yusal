#!/bin/bash
# The assistant's exam (docs/ai/exam.md) against a running gateway.
#   GATEWAY_URL=... GATEWAY_KEY=... scripts/assistant_exam.sh [--sealed | --cases FILE] [--repeat N] [--only REGEX] [--jobs N]
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GATEWAY_URL:?the gateway to examine}"
set_name=dev cases=test/exam/cases/dev.json repeat=1 jobs=4
while [ $# -gt 0 ]; do
  case "$1" in
    --sealed) set_name=sealed cases=test/exam/cases/sealed.json ;;
    --cases) set_name=other cases=$2; shift ;;
    --repeat) repeat=$2; shift ;;
    --only) export EXAM_ONLY=$2; shift ;;
    --jobs) jobs=$2; shift ;;
    *) echo "unknown: $1" >&2; exit 2 ;;
  esac
  shift
done
runs=()
# What people said stays beside their recordings, where kit.py deletes it.
into="$PWD/build/exam"
[ "$set_name" = other ] && into=$(cd "$(dirname "$cases")" && pwd)
for i in $(seq "$repeat"); do
  out="$into/$set_name-$(date +%Y%m%d-%H%M%S)-$i"
  mkdir -p "$out"
  EXAM_OUT="$out" EXAM_CASES="$cases" flutter test --no-pub -j "$jobs" test/exam/run >"$out/log.txt" 2>&1 ||
    { echo "the exam broke off:"; grep -E "Error|Exception|\[E\]" "$out/log.txt" | head -5; }
  runs+=("$out")
done
python3 test/exam/score.py "${runs[@]}" $([ "$set_name" = dev ] && echo --say)
echo "rows: ${runs[*]}"
