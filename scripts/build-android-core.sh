#!/usr/bin/env bash
# Cross-compile shared Mihomo + Tailscale Go core into Android arm64-v8a libmehocore.so
# under the external mygit build root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
GO_DIR="$REPO_ROOT/go"
source "$SCRIPT_DIR/ts-tags.sh"

TASK="android-dev"
API_LEVEL="26"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --task) TASK="$2"; shift 2 ;;
    --api)  API_LEVEL="$2"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

BUILD_PATHS_PY="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}/build-paths.py"
eval "$(python3 "$BUILD_PATHS_PY" --project meho --checkout "$REPO_ROOT" --task "$TASK" --platform android-arm64 --shell)"

export ANDROID_HOME="${ANDROID_HOME:-/Volumes/mm4_2t/data/android/sdk}"
export ANDROID_NDK_HOME="${ANDROID_NDK_HOME:-$ANDROID_HOME/ndk/29.0.14206865}"

TOOLCHAIN_BIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/bin"
if [[ ! -d "$TOOLCHAIN_BIN" ]]; then
  TOOLCHAIN_BIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-arm64/bin"
fi
CC_BIN="$TOOLCHAIN_BIN/aarch64-linux-android${API_LEVEL}-clang"
if [[ ! -x "$CC_BIN" ]]; then
  echo "ERROR: Android NDK clang not found at $CC_BIN" >&2
  exit 1
fi

export TMPDIR="$MYGIT_WORK_DIR/tmp"
export TMP="$TMPDIR"
export TEMP="$TMPDIR"

# Reuse warm Go module cache from the same checkout's external dev cache when available.
SHARED_MODCACHE="$MYGIT_CHECKOUT_DIR/dev/macos-arm64/cache/go-mod-cache"
if [[ -d "$SHARED_MODCACHE" ]]; then
  export GOMODCACHE="$SHARED_MODCACHE"
else
  export GOMODCACHE="$MYGIT_CACHE_DIR/go-mod-cache"
fi
export GOCACHE="$MYGIT_CACHE_DIR/go-build-cache"
export GOPATH="$MYGIT_CACHE_DIR/gopath"

OUT_JNILIBS="$MYGIT_WORK_DIR/android-jnilibs"
OUT_SO="$OUT_JNILIBS/arm64-v8a/libmehocore.so"
mkdir -p "$TMPDIR" "$GOMODCACHE" "$GOCACHE" "$GOPATH" "$(dirname "$OUT_SO")"

GO_BIN="$(command -v go || true)"
if [[ -z "$GO_BIN" ]]; then
  exec nix shell nixpkgs#go -c bash "$0" --task "$TASK" --api "$API_LEVEL"
fi

mihomo_ver="$(awk '/github.com\/metacubex\/mihomo / {print $2; exit}' "$GO_DIR/go.mod")"
mihomo_ver="${mihomo_ver:-v1.19.36}"

echo "Building Android libmehocore.so (Go $("$GO_BIN" version | awk '{print $3}'), mihomo $mihomo_ver, API $API_LEVEL)..." >&2
(
  cd "$GO_DIR"
  CGO_ENABLED=1 \
  GOOS=android \
  GOARCH=arm64 \
  CC="$CC_BIN" \
  CGO_LDFLAGS="-Wl,-z,max-page-size=16384" \
  "$GO_BIN" build \
    -buildmode=c-shared \
    -trimpath \
    -tags "${MEHO_GO_TAGS},cmfa" \
    -ldflags="-s -w -X github.com/metacubex/mihomo/constant.Version=$mihomo_ver" \
    -o "$OUT_SO" \
    .
)

# Remove generated c-shared header beside the .so so Gradle only packages libmehocore.so.
rm -f "$OUT_JNILIBS/arm64-v8a/libmehocore.h"
ls -lh "$OUT_SO" >&2
echo "$OUT_JNILIBS"
