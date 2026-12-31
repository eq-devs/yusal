#!/usr/bin/env bash
# Runs locally what ci.yml's check job ran: the gate before merging into dev.
# The plan goldens in test/goldens are rendered on macOS and can differ on
# Linux (docs/governance/TASKS.md, item 9).
set -euo pipefail
cd "$(dirname "$0")/.."

flutter pub get
dart format --output=none --set-exit-if-changed lib/features/editor/engine
( cd test/exam/speech && python3 -m unittest -q test_kit test_review )
# Tests first: their build hook compiles the GPU shaders into
# build/shaderbundles, an asset pubspec.yaml lists, which the analyzer
# reports as missing on a fresh checkout.
flutter test --no-pub
flutter analyze --fatal-infos
