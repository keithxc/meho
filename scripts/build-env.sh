#!/usr/bin/env bash
# Shared external build path and Android SDK discovery for both workspace and standalone clones.

meho_resolve_build_paths() {
  local repo_root="$1"
  local task_name="$2"
  local platform="${3:-}"
  local resolver="${MYGIT_TOOLS_DIR:+${MYGIT_TOOLS_DIR}/build-paths.py}"
  if [[ -z "$resolver" || ! -f "$resolver" ]]; then
    resolver="$(dirname "$repo_root")/tools/build-paths.py"
  fi
  if [[ -f "$resolver" ]]; then
    local args=(--project meho --checkout "$repo_root" --task "$task_name" --shell)
    if [[ -n "$platform" ]]; then
      args+=(--platform "$platform")
    fi
    eval "$(python3 "$resolver" "${args[@]}")"
  else
    local base="${MEHO_BUILD_ROOT:-${TMPDIR:-/tmp}/meho-build}"
    local plat_seg="${platform:-host}"
    export MYGIT_CHECKOUT_DIR="$base"
    export MYGIT_WORK_DIR="$base/$task_name/$plat_seg/work"
    export MYGIT_CACHE_DIR="$base/$task_name/$plat_seg/cache"
    export MYGIT_LOGS_DIR="$base/$task_name/$plat_seg/logs"
    export MYGIT_DIST_DIR="$base/$task_name/$plat_seg/dist"
    export MYGIT_RELEASES_DIR="$base/$task_name/$plat_seg/releases"
  fi
}

meho_resolve_android_sdk() {
  local cand
  for cand in "${ANDROID_SDK_ROOT:-}" "${ANDROID_HOME:-}" \
      "$HOME/Library/Android/sdk" "$HOME/Android/Sdk" /Volumes/*/data/android/sdk; do
    if [[ -n "$cand" && -d "$cand" ]]; then
      printf '%s\n' "$cand"
      return 0
    fi
  done
  echo "ERROR: Android SDK not found. Set ANDROID_HOME or ANDROID_SDK_ROOT." >&2
  return 1
}

meho_resolve_android_ndk() {
  local sdk_dir="$1"
  if [[ -n "${ANDROID_NDK_HOME:-}" && -d "$ANDROID_NDK_HOME" ]]; then
    printf '%s\n' "$ANDROID_NDK_HOME"
    return 0
  fi
  local latest
  latest="$(find "$sdk_dir/ndk" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1 || true)"
  if [[ -n "$latest" && -d "$latest" ]]; then
    printf '%s\n' "$latest"
    return 0
  fi
  echo "ERROR: Android NDK not found under $sdk_dir/ndk. Set ANDROID_NDK_HOME." >&2
  return 1
}
