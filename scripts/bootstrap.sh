#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "XcodeGen is missing. Install it with: brew install xcodegen"
  exit 1
fi

xcodegen generate
echo "Generated HEVCutOpen.xcodeproj — open it in Xcode."
