#!/usr/bin/env bash
# Archive Meho Release build and export/upload to TestFlight Internal Testing (zero Beta Review).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TEAM="${MEHO_APPLE_TEAM:-}"
BUNDLE_PREFIX="${MEHO_BUNDLE_PREFIX:-}"
BUILD_NUMBER="${MEHO_BUILD_NUMBER:-1}"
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
  echo "Usage: MEHO_APPLE_TEAM=<TEAM> MEHO_BUNDLE_PREFIX=<PREFIX> $0 [--build-number N] [--upload]" >&2
  exit 1
fi

BUILD_PATHS_PY="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}/build-paths.py"
eval "$(python3 "$BUILD_PATHS_PY" --project meho --checkout "$REPO_ROOT" --task "$TASK" --shell)"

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
XCFRAMEWORK="$MYGIT_WORK_DIR/frameworks.noindex/MehoCore.xcframework"

rm -rf "$PROJ_DIR/Meho.xcodeproj" "$PROJ_DIR/entitlements" "$PROJ_DIR/project.generated.yml"
mkdir -p "$PROJ_DIR/entitlements"
EFFECTIVE_GROUP="group.${BUNDLE_PREFIX}.meho"
APP_ENT="$PROJ_DIR/entitlements/MehoApp.entitlements"
TUN_ENT="$PROJ_DIR/entitlements/MehoTunnel.entitlements"
WID_ENT="$PROJ_DIR/entitlements/MehoWidgets.entitlements"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoApp/MehoApp.entitlements" > "$APP_ENT"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoTunnel/MehoTunnel.entitlements" > "$TUN_ENT"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoWidgets/MehoWidgets.entitlements" > "$WID_ENT"

python3 - "$REPO_ROOT/ios/project.yml" "$PROJ_DIR/project.generated.yml" "$BUNDLE_PREFIX" "$TEAM" "$REPO_ROOT/ios" "$XCFRAMEWORK" "$APP_ENT" "$TUN_ENT" "$WID_ENT" <<'PY'
import sys
src, dst, prefix, team, ios_dir, xcf, app_ent, tun_ent, wid_ent = sys.argv[1:]
text = open(src, "r", encoding="utf-8").read()
replacements = {
    'DEVELOPMENT_TEAM: ""': f'DEVELOPMENT_TEAM: "{team}"',
    'MEHO_BUNDLE_PREFIX: "com.example"': f'MEHO_BUNDLE_PREFIX: "{prefix}"',
    'MEHO_APP_BUNDLE_ID: "$(MEHO_BUNDLE_PREFIX).meho"': f'MEHO_APP_BUNDLE_ID: "{prefix}.meho"',
    'MEHO_TUNNEL_BUNDLE_ID: "$(MEHO_BUNDLE_PREFIX).meho.tunnel"': f'MEHO_TUNNEL_BUNDLE_ID: "{prefix}.meho.tunnel"',
    'MEHO_WIDGETS_BUNDLE_ID: "$(MEHO_BUNDLE_PREFIX).meho.widgets"': f'MEHO_WIDGETS_BUNDLE_ID: "{prefix}.meho.widgets"',
    'MEHO_APP_GROUP: "group.$(MEHO_BUNDLE_PREFIX).meho"': f'MEHO_APP_GROUP: "group.{prefix}.meho"',
    'MEHO_CORE_XCFRAMEWORK: ""': f'MEHO_CORE_XCFRAMEWORK: "{xcf}"',
    'MEHO_IOS_DIR: "$(SRCROOT)"': f'MEHO_IOS_DIR: "{ios_dir}"',
    'MEHO_APP_ENTITLEMENTS: "$(MEHO_IOS_DIR)/MehoApp/MehoApp.entitlements"': f'MEHO_APP_ENTITLEMENTS: "{app_ent}"',
    'MEHO_TUNNEL_ENTITLEMENTS: "$(MEHO_IOS_DIR)/MehoTunnel/MehoTunnel.entitlements"': f'MEHO_TUNNEL_ENTITLEMENTS: "{tun_ent}"',
    'MEHO_WIDGETS_ENTITLEMENTS: "$(MEHO_IOS_DIR)/MehoWidgets/MehoWidgets.entitlements"': f'MEHO_WIDGETS_ENTITLEMENTS: "{wid_ent}"',
    'PRODUCT_BUNDLE_IDENTIFIER: "$(MEHO_APP_BUNDLE_ID)"': f'PRODUCT_BUNDLE_IDENTIFIER: "{prefix}.meho"',
    'PRODUCT_BUNDLE_IDENTIFIER: "$(MEHO_TUNNEL_BUNDLE_ID)"': f'PRODUCT_BUNDLE_IDENTIFIER: "{prefix}.meho.tunnel"',
    'PRODUCT_BUNDLE_IDENTIFIER: "$(MEHO_WIDGETS_BUNDLE_ID)"': f'PRODUCT_BUNDLE_IDENTIFIER: "{prefix}.meho.widgets"',
    'CODE_SIGN_ENTITLEMENTS: "$(MEHO_APP_ENTITLEMENTS)"': f'CODE_SIGN_ENTITLEMENTS: "{app_ent}"',
    'CODE_SIGN_ENTITLEMENTS: "$(MEHO_TUNNEL_ENTITLEMENTS)"': f'CODE_SIGN_ENTITLEMENTS: "{tun_ent}"',
    'CODE_SIGN_ENTITLEMENTS: "$(MEHO_WIDGETS_ENTITLEMENTS)"': f'CODE_SIGN_ENTITLEMENTS: "{wid_ent}"',
}
for old, new in replacements.items():
    text = text.replace(old, new)
open(dst, "w", encoding="utf-8").write(text)
PY

xcodegen generate --spec "$PROJ_DIR/project.generated.yml" --project "$PROJ_DIR" --project-root "$REPO_ROOT/ios" >&2

ARCHIVE_PATH="$ARCHIVE_DIR/Meho.xcarchive"
rm -rf "$ARCHIVE_PATH"

# Use clean system PATH so Xcode's IDEDistributionCreateIPAStep invokes Apple /usr/bin/rsync.
PATH="/usr/bin:/bin:/usr/sbin:/sbin" xcodebuild \
  -project "$PROJ_DIR/Meho.xcodeproj" \
  -scheme Meho \
  -configuration Release \
  -sdk iphoneos \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED" \
  -archivePath "$ARCHIVE_PATH" \
  "CURRENT_PROJECT_VERSION=$BUILD_NUMBER" \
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
