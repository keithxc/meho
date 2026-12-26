# AGENTS.md

Repository instructions for `meho` — a minimal **iOS / iPadOS / Android** VPN client wrapping a shared `MetaCubeX/mihomo` Go core (VLESS REALITY + self-hosted Tailscale/Headscale + split routing) in a single OS VPN tunnel (`NEPacketTunnelProvider` on Apple platforms, `VpnService` on Android).

## Non-Negotiable Rules

- **External build output (`mm4`)**: Resolve ALL build caches, `GOCACHE`, `GOMODCACHE`, `MehoCore.xcframework`, `libmehocore.so`, Xcode `DerivedData`, Gradle build/project caches, `.app`, `.xcarchive`, `.ipa`, `.apk`, and test screenshots through `/Users/keith/mygit/tools/build-paths.py --project meho --checkout /Users/keith/mygit/meho` under `/Volumes/mm4_2t/data/mygit-build/meho/`. Never write build outputs into the source tree. Every macOS/iOS `.app` / `.xcarchive` ancestor must end with `.noindex`.
- **Zero PII / Secrets in Git**: Never commit personal names, emails, Apple Developer Team IDs, physical device UDIDs/ADB serials, host codenames in default config strings, VLESS UUIDs/private keys, VPS IPs/domains, Headscale URLs, or pre-auth keys. Inject signing/device identifiers strictly via CLI arguments or environment variables, and audit `git diff --cached` before every commit.
- **Three-part versioning**: Always use `MAJOR.MINOR.PATCH` (`0.1.0`) everywhere (`ios/project.yml`, `android/app/build.gradle.kts`, `go/engine.go`, tags, docs).
- **Modular file bounds**: Headers `<= 450` lines, source files `<= 600` lines, test files `<= 1000` lines. Always verify with `python3 /Users/keith/mygit/tools/file-bounds-guard.py --repo meho`.
- **UI & Privacy Parity**:
  - Cardless Nib-inspired hairline editorial aesthetic (`#FAF8F3` Warm Paper / `#111114` Obsidian Dark, `0.5pt/0.5dp` hairlines, zero AI-looking cards) with Japanese high-density vertical rhythm.
  - Shared design tokens: Lucide Icons (`24x24`, `1.75px` round stroke), Silex concentric opaque `18pt/18dp` anchored popovers, icon-only 3-column telemetry (`↓` / `↑` / `⚙ ✨` + `/ 50 MB`), and circular translucent glass power button (colorless glass OFF / emerald glow ON).
  - Privacy masking MUST default to ON, mask endpoints/URLs/domains/ports/UUIDs/keys across rows, logs, Copy Logs, Raw YAML preview, and node editors, and automatically re-mask when leaving the app (`scenePhase != .active` on iOS, `onStop()` on Android).
  - Keep desktop platforms out of scope unless explicitly requested by the user.

## Platform-Specific Core Invariants

### iOS / iPadOS (`go/` + `ios/`)
- **50 MiB Jetsam Budget**: `PacketTunnelProvider` caps Go memory (`debug.SetMemoryLimit`), compiles Tailscale with `scripts/ts-tags.sh` (`ts_omit_*`), disables `geo-auto-update` inside the extension, and avoids loading large remote rule-providers.
- **App Group Storage**: Runtime files (`config.yaml`, `geoip.metadb`, `geosite.dat`, `tailscale/`, `widget_snapshot.json`) live under `<AppGroup>/Library/Application Support/meho/`.
- **Adaptive Chrome**: Keep root view free of `NavigationStack` so `MehoWindowMetricsReader` accurately handles iPadOS 26/27 floating/tiled traffic lights (`UIWindowSceneDragInteraction`) and iPhone Duo outer-cover lower-75% width reclaim.

### Android (`go/*_android.*` + `android/`)
- **Non-Root Android Mode (`cmfa`)**: Always include `,cmfa` in `scripts/build-android-core.sh` `-tags` so Mihomo's `sing_tun` skips root-only `/data/system/packages.list` lookup and activates Android `VpnService` mode.
- **16 KB Page Alignment**: Link `libmehocore.so` with `CGO_LDFLAGS="-Wl,-z,max-page-size=16384"` for Android 15+/API 37 compliance.
- **Android API 30+ SELinux Netlink**: Keep `os.Setenv("FORCE_ANET", "1")` in `go/android_hooks_android.go` so Mihomo's `anet` and Tailscale `netmon` enumerate interfaces without blocked `RTM_GETLINK`.
- **Double Anti-Loop Protection**: `MehoVpnService` MUST both call `builder.addDisallowedApplication(packageName)` AND bind `VpnService.protect(fd)` via `MehoCoreBridge.nativeBindVpnService(this)` into `dialer.DefaultSocketHook` and `netns.SetAndroidProtectFunc`.
- **TUN FD Ownership**: Pass a `ParcelFileDescriptor.dup(...).detachFd()` into `nativeStart` while retaining the original `ParcelFileDescriptor` in `MehoVpnService`, set `SetNonblock(fd, true)` in Go, and close early on parse/normalize failure so `Reload()` keeps TUN open and `Stop()` tears down `tun0` cleanly without double-close or hangs.
- **Route Exclusions**: Exclude LAN/loopback/link-local ranges (`10/8`, `172.16/12`, `192.168/16`, `127/8`, `169.254/16`, `::1`, `fe80::/10`), and intentionally **do not** exclude `100.64.0.0/10` or `fd7a:115c:a1e0::/48` so Tailnet traffic enters TUN.

## Build, Test & Verification Commands

```bash
# 0. Guard & Go unit tests (macOS needs system clang for -lresolv)
python3 /Users/keith/mygit/tools/file-bounds-guard.py --repo meho
nix shell nixpkgs#go -c bash -c 'cd go && CC=/usr/bin/clang go test -v ./...'

# 1. iOS / iPadOS core + build + install + TestFlight
./scripts/build-core.sh
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target simulator
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target device
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> MEHO_DEVICE=<UDID> ./scripts/install-pad.sh
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/archive-testflight.sh --upload

# 2. Android core + JVM unit tests + Debug APK + ADB install
./scripts/build-android-core.sh
./scripts/build-android.sh --skip-core --task testDebugUnitTest
./scripts/build-android.sh --skip-core --task assembleDebug --install --serial <ADB_SERIAL>
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for IPC schemas, routing invariants, and device provisioning notes.
