#!/bin/bash
# Test the production EventKit connection lifecycle with a simulated backend.
# No permission prompts or personal calendar queries are performed.
set -euo pipefail
calendar_access_repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
calendar_access_platform_dir="$(xcrun --sdk macosx --show-sdk-platform-path)"
calendar_access_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/atoll-calendar_access-tests.XXXXXX")"
trap 'rm -rf "$calendar_access_test_dir"' EXIT
mkdir -p "$calendar_access_test_dir/CalendarAccessTests.xctest/Contents/MacOS"
cat > "$calendar_access_test_dir/CalendarAccessTests.xctest/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>CalendarAccessTests</string>
<key>CFBundleIdentifier</key><string>com.atoll.calendar_access.tests</string>
<key>CFBundlePackageType</key><string>BNDL</string>
</dict></plist>
PLIST
xcrun swiftc -emit-library -emit-module -module-name Atoll -enable-testing \
    -module-cache-path "$calendar_access_test_dir/cache" \
    -o "$calendar_access_test_dir/libAtoll.dylib" -emit-module-path "$calendar_access_test_dir/Atoll.swiftmodule" \
    "$calendar_access_repo_dir/DynamicIsland/Providers/EventKitAccessSession.swift"
xcrun swiftc -emit-library -module-name CalendarAccessTests \
    -module-cache-path "$calendar_access_test_dir/cache" \
    -I "$calendar_access_test_dir" -I "$calendar_access_platform_dir/Developer/usr/lib" \
    -L "$calendar_access_test_dir" -lAtoll -L "$calendar_access_platform_dir/Developer/usr/lib" \
    -F "$calendar_access_platform_dir/Developer/Library/Frameworks" -framework XCTest \
    -Xlinker -rpath -Xlinker "$calendar_access_test_dir" \
    -Xlinker -rpath -Xlinker "$calendar_access_platform_dir/Developer/Library/Frameworks" \
    -Xlinker -rpath -Xlinker "$calendar_access_platform_dir/Developer/usr/lib" \
    -o "$calendar_access_test_dir/CalendarAccessTests.xctest/Contents/MacOS/CalendarAccessTests" \
    "$calendar_access_repo_dir/DynamicIslandTests/EventKitAccessSessionTests.swift"
xcrun xctest "$calendar_access_test_dir/CalendarAccessTests.xctest"
