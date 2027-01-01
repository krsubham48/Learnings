#!/bin/bash
# Runs every check at the same time. Pass --ui to also run the UI test, which moves the mouse.
cd "$(dirname "$0")/.." || exit 1
mkdir -p build/logs
(cd app && xcodegen -q) || exit 1

names=() pids=()
run() {
  local name=$1; shift
  "$@" > "build/logs/$name.log" 2>&1 &
  names+=("$name") pids+=($!)
}
mac=(-project app/Learnings.xcodeproj -scheme LearningsMac -destination 'platform=macOS,arch=arm64')

run core-tests swift test --package-path Packages/LearningsCore
run engine-tests swift test --package-path Packages/LearningsEngine
run ui-package-tests swift test --package-path Packages/LearningsUI
run mac-app xcodebuild test "${mac[@]}" -derivedDataPath build/mac -only-testing:LearningsMacTests
run ios-build env -C Packages/LearningsUI xcodebuild build -scheme LearningsUI -destination generic/platform=iOS \
  -derivedDataPath "$PWD/build/ios" CODE_SIGNING_ALLOWED=NO

failed=0
finish() {
  if wait "$2"; then echo "PASS $1"; else
    echo "FAIL $1 (build/logs/$1.log)"
    grep -E "error:|✘|recorded an issue|failed" "build/logs/$1.log" | head -20
    failed=1
  fi
}
for i in "${!names[@]}"; do finish "${names[$i]}" "${pids[$i]}"; done

# On its own, so nothing else is using the computer while it clicks.
if [[ $1 == --ui ]]; then
  run ui-test xcodebuild test "${mac[@]}" -derivedDataPath build/mac -only-testing:LearningsMacUITests
  finish ui-test "${pids[${#pids[@]}-1]}"
fi
exit $failed
