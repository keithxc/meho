#!/usr/bin/env bash
# Archive Miho Release build and export/upload to TestFlight Internal Testing (zero Beta Review).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TEAM="${MIHO_APPLE_TEAM:-}"
BUNDLE_PREFIX="${MIHO_BUNDLE_PREFIX:-}"
BUILD_NUMBER="${MIHO_BUILD_NUMBER:-1}"
TASK="testflight-$(date +%Y%m%d-%H%M%S)"
UPLOAD=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --team)          TEAM="$2"; shift 2 ;;
    --bundle-prefix) BUNDLE_PREFIX="$2"; shift 2 ;;
    --build-number)  BUILD_NUMBER="$2"; shift 2 ;;
    --task)          TASK="$2"; shift 2 ;;
    --upload)        UPLOAD=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$TEAM" || -z "$BUNDLE_PREFIX" ]]; then
  echo "Usage: MIHO_APPLE_TEAM=<TEAM> MIHO_BUNDLE_PREFIX=<PREFIX> $0 [--build-number N] [--upload]" >&2
  exit 1
fi

BUILD_PATHS_PY="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}/build-paths.py"
eval "$(python3 "$BUILD_PATHS_PY" --project miho --checkout "$REPO_ROOT" --task "$TASK" --shell)"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export TMPDIR="$MYGIT_WORK_DIR/tmp"
export TMP="$TMPDIR"
export TEMP="$TMPDIR"

DERIVED="$MYGIT_CACHE_DIR/DerivedData.noindex"
PROJ_DIR="$MYGIT_WORK_DIR/xcodegen.noindex"
ARCHIVE_DIR="$MYGIT_RELEASES_DIR/archives.noindex"
EXPORT_DIR="$MYGIT_DIST_DIR/export.noindex"
mkdir -p "$TMPDIR" "$DERIVED" "$PROJ_DIR" "$ARCHIVE_DIR" "$EXPORT_DIR"

"$SCRIPT_DIR/build-core.sh" --slices device --task "$TASK"
XCFRAMEWORK="$MYGIT_WORK_DIR/frameworks.noindex/MihoCore.xcframework"

rm -rf "$PROJ_DIR/Miho.xcodeproj"
xcodegen generate --spec "$REPO_ROOT/ios/project.yml" --project "$PROJ_DIR" --project-root "$REPO_ROOT/ios" >&2

ARCHIVE_PATH="$ARCHIVE_DIR/Miho.xcarchive"
rm -rf "$ARCHIVE_PATH"

# Use clean system PATH so Xcode's IDEDistributionCreateIPAStep invokes Apple /usr/bin/rsync.
PATH="/usr/bin:/bin:/usr/sbin:/sbin" xcodebuild \
  -project "$PROJ_DIR/Miho.xcodeproj" \
  -scheme Miho \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED" \
  -archivePath "$ARCHIVE_PATH" \
  "DEVELOPMENT_TEAM=$TEAM" \
  "MIHO_BUNDLE_PREFIX=$BUNDLE_PREFIX" \
  "CURRENT_PROJECT_VERSION=$BUILD_NUMBER" \
  "MIHO_IOS_DIR=$REPO_ROOT/ios" \
  "MIHO_CORE_XCFRAMEWORK=$XCFRAMEWORK" \
  -allowProvisioningUpdates \
  archive

DEST="export"
if [[ "$UPLOAD" -eq 1 ]]; then
  DEST="upload"
fi

EXPORT_PLIST="$MYGIT_WORK_DIR/ExportOptions.plist"
cat > "$EXPORT_PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key>
  <string>${DEST}</string>
  <key>method</key>
  <string>app-store-connect</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>teamID</key>
  <string>${TEAM}</string>
  <key>manageAppVersionAndBuildNumber</key>
  <false/>
  <key>testFlightInternalTestingOnly</key>
  <true/>
</dict>
</plist>
EOF

PATH="/usr/bin:/bin:/usr/sbin:/sbin" xcodebuild \
  -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportOptionsPlist "$EXPORT_PLIST" \
  -exportPath "$EXPORT_DIR" \
  -allowProvisioningUpdates

echo "Archive: $ARCHIVE_PATH"
echo "Export ($DEST): $EXPORT_DIR"
