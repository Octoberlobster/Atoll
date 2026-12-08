#!/bin/bash
# Build a consistently signed Release app; install only when requested.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED_DATA="$ROOT/build/SignedDerivedData"
APP="$DERIVED_DATA/Build/Products/Release/Atoll.app"
DESTINATION="/Applications/Atoll.app"
INSTALL=false
ACCEPT_SIGNING_CHANGE=false

for argument in "$@"; do
    case "$argument" in
        --install) INSTALL=true ;;
        --accept-signing-change) ACCEPT_SIGNING_CHANGE=true ;;
        --help|-h)
            cat <<'EOF'
Usage: bash scripts/update_local.sh [--install] [--accept-signing-change]

Without options: build and validate a signed Release app only.
--install: update /Applications/Atoll.app, preserving the previous app as a backup.
--accept-signing-change: allow the initial migration from another signing identity.
                        macOS may require permissions again for this migration.

Uses the Apple Development identity and team configured in the Xcode project.
EOF
            exit 0 ;;
        *) echo "Unknown option: $argument" >&2; exit 2 ;;
    esac
done

if ! /usr/bin/security find-identity -v -p codesigning | /usr/bin/grep -q '"Apple Development:'; then
    echo 'No Apple Development signing identity is available. Check Xcode > Settings > Accounts > Manage Certificates.' >&2
    exit 1
fi

mkdir -p "$ROOT/build"
echo 'Building signed Release app. Full output: build/signed-build.log'
if ! /usr/bin/xcodebuild \
    -project "$ROOT/DynamicIsland.xcodeproj" \
    -scheme DynamicIsland \
    -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath "$DERIVED_DATA" \
    build > "$ROOT/build/signed-build.log" 2>&1; then
    tail -n 60 "$ROOT/build/signed-build.log" >&2
    exit 1
fi

/usr/bin/codesign --verify --deep --strict "$APP"
SIGNATURE="$(/usr/bin/codesign -dv --verbose=4 "$APP" 2>&1)"
if ! printf '%s\n' "$SIGNATURE" | /usr/bin/grep -q '^Authority=Apple Development:'; then
    echo 'Refusing app without an Apple Development certificate signature.' >&2
    exit 1
fi
if ! printf '%s\n' "$SIGNATURE" | /usr/bin/grep -Eq '^TeamIdentifier=[A-Z0-9]{10}$'; then
    echo 'Refusing app without a valid TeamIdentifier.' >&2
    exit 1
fi
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")"
if [[ "$BUNDLE_ID" != 'com.Ebullioscopic.Atoll' ]]; then
    echo "Refusing unexpected Bundle ID: $BUNDLE_ID" >&2
    exit 1
fi

echo "Verified: $APP"
printf '%s\n' "$SIGNATURE" | /usr/bin/grep -E '^(Identifier|Authority|TeamIdentifier)='

if [[ "$INSTALL" != true ]]; then
    echo 'Build ready. Add --install to update the installed app.'
    exit 0
fi

if [[ -e "$DESTINATION" ]]; then
    OLD_REQUIREMENT="$( { /usr/bin/codesign -dr - "$DESTINATION" 2>&1 || true; } | /usr/bin/sed -n 's/^\(# \)\{0,1\}designated => //p')"
    NEW_REQUIREMENT="$(/usr/bin/codesign -dr - "$APP" 2>&1 | /usr/bin/sed -n 's/^\(# \)\{0,1\}designated => //p')"
    if [[ -z "$OLD_REQUIREMENT" || -z "$NEW_REQUIREMENT" ]] ||
        ! /usr/bin/codesign --verify -R="$OLD_REQUIREMENT" "$APP" 2>/dev/null ||
        ! /usr/bin/codesign --verify -R="$NEW_REQUIREMENT" "$DESTINATION" 2>/dev/null; then
        if [[ "$ACCEPT_SIGNING_CHANGE" != true ]]; then
            echo 'Signing identity differs from the installed app. Update stopped.' >&2
            echo 'For the initial migration only, add --accept-signing-change. Permissions may need to be granted again.' >&2
            exit 1
        fi
        echo 'Initial signing migration accepted; macOS may ask for permissions again.'
    fi
fi

# Stage and verify before touching the installed app. Do not re-sign the result.
STAGE="$(/usr/bin/mktemp -d /Applications/.atoll-update.XXXXXX)"
BACKUP=''
cleanup() {
    if [[ ! -e "$DESTINATION" && -n "$BACKUP" && -d "$BACKUP/Atoll.app" ]]; then
        /bin/mv "$BACKUP/Atoll.app" "$DESTINATION"
    fi
    /bin/rm -rf "$STAGE"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
/usr/bin/ditto "$APP" "$STAGE/Atoll.app"
/usr/bin/codesign --verify --deep --strict "$STAGE/Atoll.app"

if /usr/bin/pgrep -x Atoll >/dev/null; then
    /usr/bin/osascript -e 'tell application id "com.Ebullioscopic.Atoll" to quit'
    for attempt in {1..20}; do
        if ! /usr/bin/pgrep -x Atoll >/dev/null; then break; fi
        sleep 0.5
    done
    if /usr/bin/pgrep -x Atoll >/dev/null; then
        echo 'Atoll is still running. Quit it and run the update again.' >&2
        exit 1
    fi
fi

if [[ -e "$DESTINATION" ]]; then
    BACKUP="$(/usr/bin/mktemp -d /Applications/.atoll-backup.XXXXXX)"
    /bin/mv "$DESTINATION" "$BACKUP/Atoll.app"
fi
if ! /bin/mv "$STAGE/Atoll.app" "$DESTINATION"; then
    if [[ -n "$BACKUP" ]]; then /bin/mv "$BACKUP/Atoll.app" "$DESTINATION"; fi
    exit 1
fi

echo "Updated: $DESTINATION"
if [[ -n "$BACKUP" ]]; then echo "Previous app retained at: $BACKUP/Atoll.app"; fi
/usr/bin/open "$DESTINATION"
