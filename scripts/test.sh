#!/bin/bash
# Runs every test. The window tests are split into two groups that run at the same time.
set -uo pipefail

cd "$(dirname "$0")/.."
swift build --build-tests -q || exit 1
bundle="$(swift build --show-bin-path)/PhotoViewTests.xctest"
logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT

editing="PhotoViewTests.WindowTests/testEditCropMarkupAndSave,PhotoViewTests.WindowTests/testLeavingTheEditorWithoutChangesKeepsTheFile"
others="$(grep -o 'func test[A-Za-z]*' Tests/PhotoViewTests/WindowTests.swift | sed 's/func /PhotoViewTests.WindowTests\//' | grep -vE "${editing//,/|}" | paste -sd, -)"

xcrun xctest -XCTest "$editing" "$bundle" > "$logs/editing" 2>&1 & first=$!
xcrun xctest -XCTest "$others" "$bundle" > "$logs/others" 2>&1 & second=$!
swift test --skip-build --filter PhotoViewCoreTests > "$logs/core" 2>&1 & third=$!
status=0
for job in $first $second $third; do wait "$job" || status=1; done
grep -hE "error:|recorded an issue|Test run with|Executed [1-9]" "$logs"/* | sort -u
[ $status = 0 ] && echo "All tests passed" || echo "Some tests failed"
exit $status
