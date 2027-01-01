#!/usr/bin/env bash
# Builds kind-eval on a Mac: the app's ProcessingKit as it is + KindEval.swift (no app target, no UIKit, no signing).
# Usage: tools/kind_eval/build.sh [output]
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="${1:-build/kind-eval}"
mkdir -p "$(dirname "$OUT")"
xcrun --sdk macosx swiftc --version | head -1
xcrun --sdk macosx swiftc -O -swift-version 6 -parse-as-library -target arm64-apple-macos15.0 \
  FridgeMuseum/ProcessingKit/*.swift tools/kind_eval/KindEval.swift -o "$OUT"
echo "built $OUT"
