#!/usr/bin/env bash
# Build Meho Android APK + unit tests under the external mygit build root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_DIR="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}"

TASK_NAME="android-dev"
GRADLE_TASK="assembleDebug"
SKIP_CORE=0
DO_INSTALL=0
DEVICE_SERIAL=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-core) SKIP_CORE=1; shift ;;
    --install)   DO_INSTALL=1; shift ;;
    --serial)    DEVICE_SERIAL="$2"; shift 2 ;;
    --task)      GRADLE_TASK="$2"; shift 2 ;;
    --run)       TASK_NAME="$2"; shift 2 ;;
    *)           GRADLE_TASK="$1"; shift ;;
  esac
done

eval "$(python3 "$TOOLS_DIR/build-paths.py" --project meho --checkout "$REPO_ROOT" --task "$TASK_NAME" --platform android-arm64 --shell)"

mkdir -p "$MYGIT_WORK_DIR/gradle-build" "$MYGIT_CACHE_DIR/gradle-project-cache" "$MYGIT_WORK_DIR/tmp" "$MYGIT_LOGS_DIR" "$MYGIT_DIST_DIR"

export ANDROID_HOME="${ANDROID_HOME:-/Volumes/mm4_2t/data/android/sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export TMPDIR="$MYGIT_WORK_DIR/tmp"
export TMP="$TMPDIR"
export TEMP="$TMPDIR"

CORE_JNILIBS="$MYGIT_WORK_DIR/android-jnilibs"
if [[ "$SKIP_CORE" -eq 0 || ! -f "$CORE_JNILIBS/arm64-v8a/libmehocore.so" ]]; then
  CORE_JNILIBS="$("$SCRIPT_DIR/build-android-core.sh" --task "$TASK_NAME")"
fi

cd "$REPO_ROOT/android"
./gradlew "$GRADLE_TASK" \
  -PmehoBuildDir="$MYGIT_WORK_DIR/gradle-build" \
  -PmehoCoreJniDir="$CORE_JNILIBS" \
  --project-cache-dir "$MYGIT_CACHE_DIR/gradle-project-cache" \
  --no-daemon \
  2>&1 | tee "$MYGIT_LOGS_DIR/gradle-${GRADLE_TASK}.log"

APK_PATH="$MYGIT_WORK_DIR/gradle-build/app/outputs/apk/debug/app-debug.apk"
if [[ -f "$APK_PATH" ]]; then
  DIST_APK="$MYGIT_DIST_DIR/meho-android-arm64-debug.apk"
  cp -f "$APK_PATH" "$DIST_APK"
  echo "APK ready: $DIST_APK" >&2
fi

if [[ "$DO_INSTALL" -eq 1 && -f "$APK_PATH" ]]; then
  ADB="$ANDROID_HOME/platform-tools/adb"
  if [[ -n "$DEVICE_SERIAL" ]]; then
    "$ADB" -s "$DEVICE_SERIAL" install -r "$APK_PATH"
  else
    "$ADB" install -r "$APK_PATH"
  fi
fi
