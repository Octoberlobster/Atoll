#!/bin/bash
# Exercise production Reminders logic with an isolated repository; no app host,
# authorization prompts, personal reminder reads, or writes are involved.
set -euo pipefail
reminders_repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
reminders_platform_dir="$(xcrun --sdk macosx --show-sdk-platform-path)"
reminders_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/atoll-reminders-tests.XXXXXX")"
trap 'rm -rf "$reminders_test_dir"' EXIT
mkdir -p "$reminders_test_dir/RemindersTests.xctest/Contents/MacOS"
cat > "$reminders_test_dir/RemindersTests.xctest/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>RemindersTests</string>
<key>CFBundleIdentifier</key><string>com.atoll.reminders.tests</string>
<key>CFBundlePackageType</key><string>BNDL</string>
</dict></plist>
PLIST
xcrun swiftc -emit-library -emit-module -module-name Atoll -enable-testing \
    -module-cache-path "$reminders_test_dir/cache" \
    -o "$reminders_test_dir/libAtoll.dylib" -emit-module-path "$reminders_test_dir/Atoll.swiftmodule" \
    "$reminders_repo_dir/DynamicIsland/managers/AppleRemindersManager.swift"
xcrun swiftc -emit-library -module-name RemindersTests \
    -module-cache-path "$reminders_test_dir/cache" \
    -I "$reminders_test_dir" -I "$reminders_platform_dir/Developer/usr/lib" \
    -L "$reminders_test_dir" -lAtoll -L "$reminders_platform_dir/Developer/usr/lib" \
    -F "$reminders_platform_dir/Developer/Library/Frameworks" -framework XCTest \
    -Xlinker -rpath -Xlinker "$reminders_test_dir" \
    -Xlinker -rpath -Xlinker "$reminders_platform_dir/Developer/Library/Frameworks" \
    -Xlinker -rpath -Xlinker "$reminders_platform_dir/Developer/usr/lib" \
    -o "$reminders_test_dir/RemindersTests.xctest/Contents/MacOS/RemindersTests" \
    "$reminders_repo_dir/DynamicIslandTests/AppleRemindersTests.swift"
xcrun xctest "$reminders_test_dir/RemindersTests.xctest"
