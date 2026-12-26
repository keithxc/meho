#!/usr/bin/env bash
# Cross-compile Mihomo Go core into MehoCore.xcframework under the external mygit build root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
GO_DIR="$REPO_ROOT/go"
HEADER_DIR="$REPO_ROOT/include"
source "$SCRIPT_DIR/ts-tags.sh"

SLICES="both" # device | simulator | both
TASK="dev"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --slices) SLICES="$2"; shift 2 ;;
    --task)   TASK="$2"; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

BUILD_PATHS_PY="${MYGIT_TOOLS_DIR:-/Users/keith/mygit/tools}/build-paths.py"
eval "$(python3 "$BUILD_PATHS_PY" --project meho --checkout "$REPO_ROOT" --task "$TASK" --shell)"

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
export TMPDIR="$MYGIT_WORK_DIR/tmp"
export TMP="$TMPDIR"
export TEMP="$TMPDIR"
SHARED_MODCACHE="$MYGIT_CHECKOUT_DIR/dev/macos-arm64/cache/go-mod-cache"
if [[ -d "$SHARED_MODCACHE" ]]; then
  export GOMODCACHE="$SHARED_MODCACHE"
else
  export GOMODCACHE="$MYGIT_CACHE_DIR/go-mod-cache"
fi
export GOCACHE="$MYGIT_CACHE_DIR/go-build-cache"
export GOPATH="$MYGIT_CACHE_DIR/gopath"

CORE_WORK="$MYGIT_WORK_DIR/meho-core.noindex"
OUT_DIR="$MYGIT_WORK_DIR/frameworks.noindex"
mkdir -p "$TMPDIR" "$GOMODCACHE" "$GOCACHE" "$GOPATH" "$CORE_WORK/wrappers" "$OUT_DIR"

GO_BIN="$(command -v go || true)"
if [[ -z "$GO_BIN" ]]; then
  exec nix shell nixpkgs#go -c bash "$0" --slices "$SLICES" --task "$TASK"
fi

echo "Using Go: $("$GO_BIN" version)" >&2

# Ensure go.sum is resolved cleanly on first build.
(
  cd "$GO_DIR"
  "$GO_BIN" mod tidy
)

make_cc_wrapper() {
  local name="$1" sdk="$2" min_flag="$3"
  local wrapper="$CORE_WORK/wrappers/$name"
  local sdk_path clang_bin
  sdk_path="$(xcrun --sdk "$sdk" --show-sdk-path)"
  clang_bin="$(xcrun --sdk "$sdk" --find clang)"
  cat > "$wrapper" <<EOF
#!/usr/bin/env bash
exec "$clang_bin" -arch arm64 -isysroot "$sdk_path" $min_flag "\$@"
EOF
  chmod +x "$wrapper"
  echo "$wrapper"
}

build_slice() {
  local name="$1" sdk="$2" min_flag="$3" extra_tags="$4"
  local slice_dir="$CORE_WORK/$name"
  rm -rf "$slice_dir"
  mkdir -p "$slice_dir/headers"
  cp "$HEADER_DIR/meho_core.h" "$slice_dir/headers/meho_core.h"
  cp "$HEADER_DIR/module.modulemap" "$slice_dir/headers/module.modulemap"

  local cc
  cc="$(make_cc_wrapper "cc-$name.sh" "$sdk" "$min_flag")"
  local tags="$MEHO_GO_TAGS"
  if [[ -n "$extra_tags" ]]; then
    tags="$tags,$extra_tags"
  fi

  local mihomo_ver
  mihomo_ver="$(awk '/github.com\/metacubex\/mihomo / {print $2; exit}' "$GO_DIR/go.mod")"
  mihomo_ver="${mihomo_ver:-v1.19.36}"

  echo "Building MehoCore ($name, mihomo $mihomo_ver)..." >&2
  (
    cd "$GO_DIR"
    CGO_ENABLED=1 \
    GOOS=ios \
    GOARCH=arm64 \
    CC="$cc" \
    "$GO_BIN" build \
      -buildmode=c-archive \
      -trimpath \
      -tags "$tags" \
      -ldflags="-s -w -X github.com/metacubex/mihomo/constant.Version=$mihomo_ver" \
      -o "$slice_dir/libmehocore.a" \
      .
  )
  ls -lh "$slice_dir/libmehocore.a" >&2
}

XC_ARGS=()
if [[ "$SLICES" == "device" || "$SLICES" == "both" ]]; then
  build_slice "ios-arm64" "iphoneos" "-miphoneos-version-min=17.0" ""
  XC_ARGS+=(-library "$CORE_WORK/ios-arm64/libmehocore.a" -headers "$CORE_WORK/ios-arm64/headers")
fi
if [[ "$SLICES" == "simulator" || "$SLICES" == "both" ]]; then
  build_slice "ios-arm64-simulator" "iphonesimulator" "-mios-simulator-version-min=17.0" "ios_simulator"
  XC_ARGS+=(-library "$CORE_WORK/ios-arm64-simulator/libmehocore.a" -headers "$CORE_WORK/ios-arm64-simulator/headers")
fi

XCFRAMEWORK="$OUT_DIR/MehoCore.xcframework"
rm -rf "$XCFRAMEWORK"
xcodebuild -create-xcframework "${XC_ARGS[@]}" -output "$XCFRAMEWORK" >&2
echo "$XCFRAMEWORK"
