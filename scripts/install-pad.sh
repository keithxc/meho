#!/usr/bin/env bash
# Build, sign, install, and optionally launch Miho on a connected physical iPad / iPhone.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEAM="${MIHO_APPLE_TEAM:-}"
BUNDLE_PREFIX="${MIHO_BUNDLE_PREFIX:-}"
DEVICE="${MIHO_DEVICE:-}"
CONFIG="Debug"
TASK="dev"
LAUNCH=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --team)          TEAM="$2"; shift 2 ;;
    --bundle-prefix) BUNDLE_PREFIX="$2"; shift 2 ;;
    --device)        DEVICE="$2"; shift 2 ;;
    --config)        CONFIG="$2"; shift 2 ;;
    --task)          TASK="$2"; shift 2 ;;
    --no-launch)     LAUNCH=0; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [[ -z "$TEAM" || -z "$BUNDLE_PREFIX" || -z "$DEVICE" ]]; then
  echo "Usage: MIHO_APPLE_TEAM=<TEAM> MIHO_BUNDLE_PREFIX=<PREFIX> MIHO_DEVICE=<UDID> $0" >&2
  exit 1
fi

APP_PATH="$("$SCRIPT_DIR/build-ios.sh" --target device --config "$CONFIG" --task "$TASK" --team "$TEAM" --bundle-prefix "$BUNDLE_PREFIX")"
echo "Installing $APP_PATH to device $DEVICE..." >&2
xcrun devicectl device install app --device "$DEVICE" "$APP_PATH"

if [[ "$LAUNCH" -eq 1 ]]; then
  BUNDLE_ID="${BUNDLE_PREFIX}.miho"
  echo "Launching $BUNDLE_ID on device $DEVICE..." >&2
  xcrun devicectl device process launch --device "$DEVICE" "$BUNDLE_ID"
fi
