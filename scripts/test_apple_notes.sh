#!/bin/bash
# Run the production Notes sync code without launching Atoll or reading Notes.
# First build the app so its Defaults dependency is available. AppleScript is
# compiled against the installed Notes dictionary but is never executed.
set -euo pipefail

notes_repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
notes_products_dir="${ATOLL_NOTES_PRODUCTS_DIR:-$notes_repo_dir/build/DerivedData/Build/Products/Release}"
notes_platform_dir="$(xcrun --sdk macosx --show-sdk-platform-path)"
notes_test_dir="$(mktemp -d "${TMPDIR:-/tmp}/atoll-notes-tests.XXXXXX")"
trap 'rm -rf "$notes_test_dir"' EXIT

if [[ ! -f "$notes_products_dir/Defaults.o" ]]; then
    echo "Build Atoll first, or set ATOLL_NOTES_PRODUCTS_DIR to its build products directory." >&2
    exit 1
fi
mkdir -p "$notes_test_dir/NotesTests.xctest/Contents/MacOS"

# Compile the actual NoteItem declaration and relevant Defaults keys from the
# app, avoiding unrelated app services and the app-hosted test target.
python3 - "$notes_repo_dir" "$notes_test_dir" <<'PY'
from pathlib import Path
import plistlib
import sys
root, output = map(Path, sys.argv[1:])
source = (root / 'DynamicIsland/models/Constants.swift').read_text()
note = source[source.index('struct NoteItem:'):source.index('\nenum ColorExtractionMode:')]
key_names = ['savedNotes', 'enableAppleNotesSync', 'appleNotesPendingDeletions', 'appleNotesLastSyncDate']
keys = '\n'.join(line for line in source.splitlines()
                 if any('static let ' + key + ' =' in line for key in key_names))
(output / 'NotesModel.swift').write_text(
    'import Foundation\nimport SwiftUI\nimport Defaults\n' + note
    + '\nextension Defaults.Keys {\n' + keys + '\n}\n')
with (output / 'NotesTests.xctest/Contents/Info.plist').open('wb') as file:
    plistlib.dump({'CFBundleExecutable': 'NotesTests',
                  'CFBundleIdentifier': 'com.atoll.notes.focusedtests',
                  'CFBundlePackageType': 'BNDL'}, file)
PY

xcrun swiftc -emit-library -emit-module -module-name Atoll -enable-testing \
    -profile-generate -module-cache-path "$notes_test_dir/cache" \
    -I "$notes_products_dir" -o "$notes_test_dir/libAtoll.dylib" \
    -emit-module-path "$notes_test_dir/Atoll.swiftmodule" \
    "$notes_repo_dir/DynamicIsland/managers/AppleNotesSyncManager.swift" \
    "$notes_repo_dir/DynamicIsland/managers/AppleNotesScriptTransport.swift" \
    "$notes_test_dir/NotesModel.swift" "$notes_products_dir/Defaults.o"

xcrun swiftc -emit-library -module-name NotesTests \
    -module-cache-path "$notes_test_dir/cache" \
    -I "$notes_test_dir" -I "$notes_products_dir" \
    -I "$notes_platform_dir/Developer/usr/lib" \
    -L "$notes_test_dir" -lAtoll -L "$notes_platform_dir/Developer/usr/lib" \
    -F "$notes_platform_dir/Developer/Library/Frameworks" -framework XCTest \
    -Xlinker -rpath -Xlinker "$notes_test_dir" \
    -Xlinker -rpath -Xlinker "$notes_platform_dir/Developer/Library/Frameworks" \
    -Xlinker -rpath -Xlinker "$notes_platform_dir/Developer/usr/lib" \
    -o "$notes_test_dir/NotesTests.xctest/Contents/MacOS/NotesTests" \
    "$notes_repo_dir/DynamicIslandTests/AppleNotesSyncTests.swift"

LLVM_PROFILE_FILE="$notes_test_dir/tests.profraw" \
    xcrun xctest "$notes_test_dir/NotesTests.xctest"
