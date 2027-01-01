#!/bin/bash
# Builds the Mac app and opens it.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/logs
(cd app && xcodegen -q)
xcodebuild build -project app/Learnings.xcodeproj -scheme LearningsMac -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/release > build/logs/release.log 2>&1 \
  || { grep -E "error:" build/logs/release.log; exit 1; }
open build/release/Build/Products/Release/Learnings.app
