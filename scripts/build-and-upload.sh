#!/bin/bash
#
# build-and-upload.sh - Build, archive, and upload WristFrame to TestFlight
#
# Usage:
#   ./scripts/build-and-upload.sh [options]
#
# Options:
#   --api-key KEY_ID         App Store Connect API Key ID
#   --api-issuer ISSUER_ID   App Store Connect Issuer ID
#   --api-key-path PATH      Path to .p8 private key file
#   --version X.Y            Override marketing version
#   --build-number NUMBER    Override build number (default: timestamp)
#   --skip-upload            Archive and export locally without uploading
#   --help                   Show this help message
#
# Environment variables (alternative to flags):
#   ASC_KEY_ID       API Key ID
#   ASC_ISSUER_ID    Issuer ID
#   ASC_KEY_PATH     Path to .p8 file (auto-discovered if omitted)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
PROJECT="$PROJECT_ROOT/WristFrame.xcodeproj"
SCHEME="WristFrame"
EXPORT_OPTIONS="$SCRIPT_DIR/ExportOptions.plist"
BUILD_DIR="$PROJECT_ROOT/build"
BUILD_NUMBER="$(date +"%Y%m%d%H%M")"

ARCHIVE_PATH="$BUILD_DIR/WristFrame-${BUILD_NUMBER}.xcarchive"
EXPORT_PATH="$BUILD_DIR/export"

SKIP_UPLOAD=false
MARKETING_VERSION=""
API_KEY_ID="${ASC_KEY_ID:-}"
API_ISSUER_ID="${ASC_ISSUER_ID:-}"
API_KEY_PATH="${ASC_KEY_PATH:-}"

CURRENT_PHASE="init"

log() { echo "-> $1"; }
ok() { echo "OK: $1"; }
warn() { echo "WARN: $1"; }
fail() { echo "ERROR: $1" >&2; }

trap 'fail "Build failed during phase: $CURRENT_PHASE"' ERR

usage() {
    sed -n '3,20p' "$0" | sed 's/^# *//'
    exit 0
}

expand_path() {
    local path="$1"
    if [[ "$path" == "~/"* ]]; then
        printf '%s\n' "$HOME/${path#~/}"
    else
        printf '%s\n' "$path"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --api-key)
            API_KEY_ID="$2"
            shift 2
            ;;
        --api-issuer)
            API_ISSUER_ID="$2"
            shift 2
            ;;
        --api-key-path)
            API_KEY_PATH="$2"
            shift 2
            ;;
        --version)
            MARKETING_VERSION="$2"
            shift 2
            ;;
        --build-number)
            BUILD_NUMBER="$2"
            ARCHIVE_PATH="$BUILD_DIR/WristFrame-${BUILD_NUMBER}.xcarchive"
            shift 2
            ;;
        --skip-upload)
            SKIP_UPLOAD=true
            shift
            ;;
        --help|-h)
            usage
            ;;
        *)
            fail "Unknown option: $1"
            usage
            ;;
    esac
done

if [[ -n "$API_KEY_PATH" ]]; then
    API_KEY_PATH="$(expand_path "$API_KEY_PATH")"
fi

echo ""
echo "Phase 0: Validate"
echo "-----------------"
CURRENT_PHASE="validate"

if ! command -v xcodebuild >/dev/null 2>&1; then
    fail "xcodebuild not found. Install Xcode and select it with xcode-select."
    exit 1
fi
ok "$(xcodebuild -version | head -1)"

if [[ ! -d "$PROJECT" ]]; then
    fail "Xcode project not found at: $PROJECT"
    exit 1
fi
ok "Project: $PROJECT"

if [[ ! -f "$EXPORT_OPTIONS" ]]; then
    fail "ExportOptions.plist not found at: $EXPORT_OPTIONS"
    exit 1
fi
ok "Export options: $EXPORT_OPTIONS"

if ! xcodebuild -project "$PROJECT" -list 2>/dev/null | grep -q "^[[:space:]]*$SCHEME$"; then
    fail "Scheme '$SCHEME' not found in $PROJECT"
    exit 1
fi
ok "Scheme: $SCHEME"

if [[ "$SKIP_UPLOAD" == false ]]; then
    if [[ -z "$API_KEY_ID" ]]; then
        fail "API Key ID required. Set ASC_KEY_ID or pass --api-key."
        exit 1
    fi

    if [[ -z "$API_ISSUER_ID" ]]; then
        fail "Issuer ID required. Set ASC_ISSUER_ID or pass --api-issuer."
        exit 1
    fi

    if [[ -z "$API_KEY_PATH" ]]; then
        API_KEY_PATH="$HOME/.appstoreconnect/private_keys/AuthKey_${API_KEY_ID}.p8"
    fi

    if [[ ! -f "$API_KEY_PATH" ]]; then
        fail "API key file not found: $API_KEY_PATH"
        exit 1
    fi

    ok "App Store Connect API key: $API_KEY_ID"
    ok "API key path: $API_KEY_PATH"
else
    warn "Upload skipped. API key validation skipped."
fi

echo ""
echo "Phase 1: Clean"
echo "--------------"
CURRENT_PHASE="clean"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"
ok "Build directory ready: $BUILD_DIR"

echo ""
echo "Phase 2: Resolve Packages"
echo "-------------------------"
CURRENT_PHASE="resolve-packages"

log "Resolving Swift package dependencies..."
xcodebuild -project "$PROJECT" \
    -scheme "$SCHEME" \
    -resolvePackageDependencies \
    >"$BUILD_DIR/resolve-packages.log" 2>&1
ok "Package dependencies resolved"

echo ""
echo "Phase 3: Archive"
echo "----------------"
CURRENT_PHASE="archive"

log "Build number: $BUILD_NUMBER"

ARCHIVE_ARGS=(
    -project "$PROJECT"
    -scheme "$SCHEME"
    -configuration Release
    -archivePath "$ARCHIVE_PATH"
    -destination "generic/platform=iOS"
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
    -allowProvisioningUpdates
)

if [[ -n "$MARKETING_VERSION" ]]; then
    ARCHIVE_ARGS+=(MARKETING_VERSION="$MARKETING_VERSION")
    log "Marketing version: $MARKETING_VERSION"
fi

if [[ -n "$API_KEY_ID" && -n "$API_ISSUER_ID" && -n "$API_KEY_PATH" ]]; then
    ARCHIVE_ARGS+=(
        -authenticationKeyPath "$API_KEY_PATH"
        -authenticationKeyID "$API_KEY_ID"
        -authenticationKeyIssuerID "$API_ISSUER_ID"
    )
fi

log "Archiving $SCHEME..."
set +e
xcodebuild archive "${ARCHIVE_ARGS[@]}" >"$BUILD_DIR/archive.log" 2>&1
ARCHIVE_EXIT=$?
set -e

grep -E '^\*\*|error:|warning:' "$BUILD_DIR/archive.log" || true

if [[ $ARCHIVE_EXIT -ne 0 || ! -d "$ARCHIVE_PATH" ]]; then
    fail "Archive failed with exit code $ARCHIVE_EXIT. See $BUILD_DIR/archive.log"
    exit 1
fi

ok "Archive created: $ARCHIVE_PATH"

echo ""
if [[ "$SKIP_UPLOAD" == true ]]; then
    echo "Phase 4: Export"
    echo "---------------"
    CURRENT_PHASE="export"

    EXPORT_OPTIONS_LOCAL="$BUILD_DIR/ExportOptions-local.plist"
    cp "$EXPORT_OPTIONS" "$EXPORT_OPTIONS_LOCAL"
    /usr/libexec/PlistBuddy -c "Delete :destination" "$EXPORT_OPTIONS_LOCAL" >/dev/null 2>&1 || true

    EXPORT_ARGS=(
        -exportArchive
        -archivePath "$ARCHIVE_PATH"
        -exportOptionsPlist "$EXPORT_OPTIONS_LOCAL"
        -exportPath "$EXPORT_PATH"
        -allowProvisioningUpdates
    )
else
    echo "Phase 4: Export and Upload"
    echo "--------------------------"
    CURRENT_PHASE="export-upload"

    EXPORT_ARGS=(
        -exportArchive
        -archivePath "$ARCHIVE_PATH"
        -exportOptionsPlist "$EXPORT_OPTIONS"
        -exportPath "$EXPORT_PATH"
        -allowProvisioningUpdates
        -authenticationKeyPath "$API_KEY_PATH"
        -authenticationKeyID "$API_KEY_ID"
        -authenticationKeyIssuerID "$API_ISSUER_ID"
    )
fi

log "Exporting archive..."
set +e
xcodebuild "${EXPORT_ARGS[@]}" >"$BUILD_DIR/export.log" 2>&1
EXPORT_EXIT=$?
set -e

grep -E '^\*\*|error:|warning:|Export|Upload' "$BUILD_DIR/export.log" || true

if [[ $EXPORT_EXIT -ne 0 ]]; then
    fail "Export/upload failed with exit code $EXPORT_EXIT. See $BUILD_DIR/export.log"
    warn "The archive was created successfully and can be distributed manually in Xcode Organizer."
    exit 1
fi

echo ""
echo "Build Complete"
echo "--------------"

if [[ -n "$MARKETING_VERSION" ]]; then
    DISPLAY_VERSION="$MARKETING_VERSION"
else
    DISPLAY_VERSION="$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleShortVersionString" "$ARCHIVE_PATH/Info.plist" 2>/dev/null || echo "unknown")"
fi

echo "Version: $DISPLAY_VERSION ($BUILD_NUMBER)"
echo "Archive: $ARCHIVE_PATH"

if [[ "$SKIP_UPLOAD" == true ]]; then
    echo "Export: $EXPORT_PATH"
else
    ok "Uploaded to App Store Connect. TestFlight processing can take several minutes."
fi
echo ""
