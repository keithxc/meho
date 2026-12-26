# Meho

Minimal native **iOS / iPadOS / Android** VPN client wrapping a shared [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo) Go core inside each platform's single VPN slot (`NEPacketTunnelProvider` on Apple platforms, `VpnService` on Android).

**Product Page**: [keithxc.github.io/meho](https://keithxc.github.io/meho/) · **Portfolio**: [keithxc.github.io](https://keithxc.github.io/)

Designed for running **VLESS REALITY** (split-routed public proxy) and **self-hosted Tailscale / Headscale** (`type: tailscale` via embedded `tsnet` + `tailscale://` MagicDNS) simultaneously inside one tunnel.

## Highlights

- **Shared Go Core (`go/`)**: Single Mihomo `v1.19.36` + embedded Tailscale `tsnet` codebase compiled into `MehoCore.xcframework` (iOS/iPadOS `arm64` device + simulator) and 16 KB-aligned `libmehocore.so` (Android `arm64-v8a` with JNI `VpnService.protect` + `FORCE_ANET=1`).
- **Editorial Cardless UI**: Warm Paper (`#FAF8F3`) / Obsidian Dark (`#111114`) single-screen workspace with 0.5pt/0.5dp hairlines, Japanese high-density vertical rhythm, pure-icon 3-column telemetry (`↓` / `↑` / `⚙ ✨` + `/ 50 MB`), circular translucent glass power button (colorless OFF / emerald ON), Lucide Icons, and Silex-style concentric anchored option popovers.
- **Privacy Masking by Default**: Nib-inspired presentation redactor hides IPv4/IPv6 addresses, domains, ports, URLs, UUIDs, and Tailscale/Headscale keys across rows, logs, copy output, Raw YAML previews, and node editors; automatically re-masks whenever the app moves to the background.
- **Platform & Distribution Policy**: Distributed privately via **TestFlight Internal Testing** (`testFlightInternalTestingOnly = true`, automatic internal group distribution, 90-day cycle — intentionally not published on the public App Store) on Apple platforms, and local `arm64-v8a` APK installation on Android.
- **Zero Disk Logging**: `go/logbuf.go` keeps a bounded 400-entry in-memory ring buffer only (no log files written to flash); `tsnet` compiles with `ts_omit_logtail` + `SetNoLogsNoSupport()`. Both iOS and Android display a compact 4-line single-line log preview with tap-to-expand search & 80-line scrollable view.
- **Built-in Split-Routing Controls**: Offline `geoip.metadb` Country Direct switcher (`CN / HK / TW / JP / SG / US / TH / MY / Global`), 7 surgical YAML rule toggles (Tailscale Private Net, LAN Direct, Apple/iCloud Direct, China Apps Direct, Overseas Fast Proxy, Block Invalid Domains, Anti-DNS Leak), `vless://` URI parser, and Headscale/Tailscale node editor.
- **Native System Controls**:
  - **iOS / iPadOS**: Control Center VPN & Mode `ControlWidget`s, Home/Lock Screen `MehoDashboardWidget`, App Shortcuts, iPadOS 26/27 window traffic lights & drag bar, and iPhone Duo folded/unfolded adaptation.
  - **Android**: Quick Settings Tile (`TileService`), Home Screen Dashboard Widget (`AppWidgetProvider`), foreground `specialUse` VPN service, and boot auto-reconnect receiver.
- **Brand Icon (`design/icon/`)**: `M1` 45° golden tangent oil-meniscus hidden-`T` 9-dot icon in Light, Dark, Android Adaptive, and Monochrome variants.

## Repository Layout

| Path | Description |
|------|-------------|
| [`go/`](go/) | Shared Go Mihomo + `tsnet` core, C99 ABI (`capi.go`), and Android JNI/protect hooks (`android_hooks_android.go`, `android_jni_android.c`). |
| [`include/`](include/) | C header and Clang module map for `MehoCore.xcframework`. |
| [`ios/`](ios/) | SwiftUI app (`MehoApp`), `NEPacketTunnelProvider` (`MehoTunnel`), Widgets/Control Center (`MehoWidgets`), shared models/privacy/YAML editor (`Shared`), and XCTest suite (`MehoTests`). |
| [`android/`](android/) | Native Kotlin Android app (`com.keithxc.meho`) with `MehoVpnService`, 1:1 UI parity (`ui/`), Quick Settings tile, Home Screen widget, and JVM unit tests. |
| [`design/icon/`](design/icon/) | Canonical `M1` Light/Dark SVG icon sources. |
| [`scripts/`](scripts/) | External-root build, test, install, and TestFlight scripts for Go, iOS/iPadOS, and Android. |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Architecture, single-tunnel routing invariants, platform matrix, and provisioning notes. |

## Quick Start

All build intermediates, caches, frameworks, APKs, archives, and screenshots are written to the external build root resolved by `tools/build-paths.py` (never inside the repository).

### iOS / iPadOS

```bash
# Build MehoCore.xcframework (device + simulator)
./scripts/build-core.sh

# Build for Simulator or Device
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target simulator
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target device

# Install on connected physical iPad / iPhone
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> MEHO_DEVICE=<UDID> ./scripts/install-pad.sh

# Archive & upload to TestFlight Internal Testing
MEHO_APPLE_TEAM=<TEAM_ID> MEHO_BUNDLE_PREFIX=<PREFIX> ./scripts/archive-testflight.sh --upload
```

### Android (`arm64-v8a`)

```bash
# Build Go core (libmehocore.so), run JVM unit tests, and assemble Debug APK
./scripts/build-android.sh --task testDebugUnitTest
./scripts/build-android.sh --skip-core --task assembleDebug

# Install directly to a connected ADB device
./scripts/build-android.sh --skip-core --task assembleDebug --install --serial <ADB_SERIAL>
```

## License

**GNU GPL-3.0 + No Claude (`LicenseRef-GPL-3.0-No-Claude`)**. See [LICENSE](LICENSE) for the full license terms and No Claude exclusion, [COPYING](COPYING) for the unmodified verbatim GNU General Public License v3.0 text, and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) & [LUCIDE-LICENSE.txt](LUCIDE-LICENSE.txt) for upstream open-source attributions (`MetaCubeX/mihomo`, `Tailscale/tsnet`, Lucide Icons, AndroidX).
