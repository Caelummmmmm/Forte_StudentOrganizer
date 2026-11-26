#!/bin/bash
# Build verification only. Runtime testing and screenshots remain separate work.
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This command requires a Mac with Xcode installed." >&2
  exit 1
fi
cd "$project_dir"
mkdir -p build
xcodebuild -version
xcodebuild -project StudentOrganizer.xcodeproj \
  -scheme StudentOrganizer -configuration Debug \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build \
  2>&1 | tee build/xcodebuild-simulator.log
echo "Build completed. Next, run the app in Xcode and complete Documentation/03_Test_Checklist.txt."
