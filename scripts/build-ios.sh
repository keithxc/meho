#!/usr/bin/env bash
# Generate Meho.xcodeproj in external work dir and build for simulator or device.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TARGET="device" # device | simulator
CONFIG="Debug"
TASK="dev"
TEAM="${MEHO_APPLE_TEAM:-}"
BUNDLE_PREFIX="${MEHO_BUNDLE_PREFIX:-}"
SKIP_CORE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)        TARGET="$2"; shift 2 ;;
    --config)        CONFIG="$2"; shift 2 ;;
    --task)          TASK="$2"; shift 2 ;;
    --team)          TEAM="$2"; shift 2 ;;
    --bundle-prefix) BUNDLE_PREFIX="$2"; shift 2 ;;
    --skip-core)     SKIP_CORE=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

BUILD_PATHS_PY="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}/build-paths.py"
eval "$(python3 "$BUILD_PATHS_PY" --project meho --checkout "$REPO_ROOT" --task "$TASK" --shell)"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export TMPDIR="$MYGIT_WORK_DIR/tmp"
export TMP="$TMPDIR"
export TEMP="$TMPDIR"

DERIVED="$MYGIT_CACHE_DIR/DerivedData.noindex"
PROJ_DIR="$MYGIT_WORK_DIR/xcodegen.noindex"
XCFRAMEWORK="$MYGIT_WORK_DIR/frameworks.noindex/MehoCore.xcframework"
mkdir -p "$TMPDIR" "$DERIVED" "$PROJ_DIR" "$MYGIT_LOGS_DIR"

if [[ "$SKIP_CORE" -eq 0 ]]; then
  if [[ "$TARGET" == "device" && ! -f "$XCFRAMEWORK/ios-arm64/libmehocore.a" ]]; then
    "$SCRIPT_DIR/build-core.sh" --slices device --task "$TASK"
  elif [[ "$TARGET" == "simulator" && ! -f "$XCFRAMEWORK/ios-arm64-simulator/libmehocore.a" ]]; then
    "$SCRIPT_DIR/build-core.sh" --slices simulator --task "$TASK"
  fi
fi

# Render concrete entitlements + xcodegen spec in external work directory (zero Team ID/prefix hardcoded in Git).
rm -rf "$PROJ_DIR/Meho.xcodeproj" "$PROJ_DIR/entitlements" "$PROJ_DIR/project.generated.yml"
mkdir -p "$PROJ_DIR/entitlements"
EFFECTIVE_PREFIX="${BUNDLE_PREFIX:-com.example}"
EFFECTIVE_GROUP="group.${EFFECTIVE_PREFIX}.meho"
APP_ENT="$PROJ_DIR/entitlements/MehoApp.entitlements"
TUN_ENT="$PROJ_DIR/entitlements/MehoTunnel.entitlements"
WID_ENT="$PROJ_DIR/entitlements/MehoWidgets.entitlements"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoApp/MehoApp.entitlements" > "$APP_ENT"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoTunnel/MehoTunnel.entitlements" > "$TUN_ENT"
sed "s|\$(MEHO_APP_GROUP)|${EFFECTIVE_GROUP}|g" "$REPO_ROOT/ios/MehoWidgets/MehoWidgets.entitlements" > "$WID_ENT"

python3 - "$REPO_ROOT/ios/project.yml" "$PROJ_DIR/project.generated.yml" "$EFFECTIVE_PREFIX" "$TEAM" "$REPO_ROOT/ios" "$XCFRAMEWORK" "$APP_ENT" "$TUN_ENT" "$WID_ENT" <<'PY'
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

XCODE_ARGS=(
  -project "$PROJ_DIR/Meho.xcodeproj"
  -scheme Meho
  -configuration "$CONFIG"
  -derivedDataPath "$DERIVED"
)

if [[ -n "$BUNDLE_PREFIX" ]]; then
  XCODE_ARGS+=("MEHO_BUNDLE_PREFIX=$BUNDLE_PREFIX")
fi

if [[ "$TARGET" == "device" ]]; then
  if [[ -z "$TEAM" ]]; then
    echo "Error: MEHO_APPLE_TEAM (or --team) is required for device builds." >&2
    exit 1
  fi
  XCODE_ARGS+=(
    -sdk iphoneos
    -destination "generic/platform=iOS"
    "DEVELOPMENT_TEAM=$TEAM"
    -allowProvisioningUpdates
  )
else
  XCODE_ARGS+=(
    -sdk iphonesimulator
    -destination "generic/platform=iOS Simulator"
    CODE_SIGNING_ALLOWED=NO
  )
fi

PATH="/usr/bin:/bin:/usr/sbin:/sbin:$PATH" xcodebuild "${XCODE_ARGS[@]}" build >&2

if [[ "$TARGET" == "device" ]]; then
  APP_PATH="$DERIVED/Build/Products/${CONFIG}-iphoneos/Meho.app"
else
  APP_PATH="$DERIVED/Build/Products/${CONFIG}-iphonesimulator/Meho.app"
fi

if [[ ! -d "$APP_PATH" ]]; then
  echo "Error: expected built app at $APP_PATH" >&2
  exit 1
fi
echo "$APP_PATH"
