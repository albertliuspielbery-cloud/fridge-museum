#!/usr/bin/env bash
# Builds paper-eval on a Mac: the app's ProcessingKit as it is + PaperEval.swift (no app target, no UIKit, no signing).
# Usage: tools/paper_port/build.sh [output]
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="${1:-build/paper-eval}"
mkdir -p "$(dirname "$OUT")"
xcrun --sdk macosx swiftc --version | head -1
xcrun --sdk macosx swiftc -O -swift-version 6 -parse-as-library -target arm64-apple-macos15.0 \
  FridgeMuseum/ProcessingKit/*.swift tools/paper_port/PaperEval.swift -o "$OUT"
echo "built $OUT"
