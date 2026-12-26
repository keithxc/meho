# Meho Architecture & Operations Guide

## 1. Shared Go Core & Cross-Platform Bridge

Both iOS/iPadOS and Android link the exact same Mihomo + embedded Tailscale (`tsnet`) Go engine in [`go/`](../go/):

| File | Build Scope | Responsibility |
|------|-------------|----------------|
| `go/engine.go` | All | Engine lifecycle (`Start`, `Reload`, `Stop`, `NotifyNetworkChange`), YAML normalization (`tun.stack=gvisor`, `auto-route=false`, `auto-detect-interface=false`, `geo-auto-update=false`, relative `tailscale/` state dir), memory budget (`debug.SetMemoryLimit`), and async `tsnet` warmup probe (`100.100.100.100:53`). |
| `go/api.go` | All | JSON RPC dispatcher (`status`, `proxies`, `select`, `delay`, `mode`, `logs`, `clear_logs`, `gc`). Tailscale outbounds probe `100.100.100.100:53` directly rather than external HTTP URLs. On Android, reports live Go core `HeapInuse + StackInuse` (excluding ART/framework process RSS). |
| `go/logbuf.go` | All | Pure in-memory 400-entry circular ring buffer (zero disk writes) subscribed to Mihomo logs, extracting Headscale/Tailscale authentication URLs and connection status notes. |
| `go/capi.go` | All | C99 ABI (`meho_version`, `meho_extract_tun_settings`, `meho_start`, `meho_reload`, `meho_stop`, `meho_notify_network_change`, `meho_handle_ipc`, `meho_free_string`). |
| `go/platform_other.go` | `!android` | No-op platform TUN hooks for Apple platforms. |
| `go/android_hooks_android.go` | `android` | Sets `FORCE_ANET=1`, hooks `dialer.DefaultSocketHook` and `netns.SetAndroidProtectFunc` to `VpnService.protect(fd)`, sets `O_NONBLOCK` on supplied TUN fd, and closes fd on early parse error. |
| `go/android_jni_android.c` | `android` | `JNI_OnLoad`, thread-safe `meho_android_protect_fd` upcall, and `Java_com_keithxc_meho_core_MehoCoreBridge_*` wrappers delegating directly to `go/capi.go`. |

### Build Tags (`scripts/ts-tags.sh`)

- `with_gvisor`: enables Mihomo gVisor TUN stack and native `type: tailscale` outbound adapter.
- `ts_omit_*`: strips Tailscale telemetry, SSH, Taildrop, Drive, ACME, cloud, desktop, and server subsystems to reduce binary size and RSS (keeping `serve` enabled as required by `metacubex/tailscale/tsnet`).
- `cmfa` (Android `scripts/build-android-core.sh` only): enables Mihomo's non-root Android `VpnService` mode so `sing_tun` skips root-only `/data/system/packages.list` lookup and attaches directly to the supplied `tun0` fd.

## 2. Single-Tunnel Split Routing (VLESS + Headscale/Tailscale)

Both iOS and Android only allow one active OS VPN tunnel at a time. Meho combines public proxy and private Tailnet inside Mihomo:

1. **TUN & Fake-IP**:
   - IPv4 TUN `198.18.0.1/16`, IPv6 TUN `fdfe:dcba:9876::1/126`, TUN DNS `198.18.0.2`.
   - Mihomo hijacks `any:53` and `tcp://any:53` inside TUN without opening local listener ports (`port: 0`, `mixed-port: 0`, `external-controller: ""`).
2. **Tailscale / Headscale Plane**:
   - `proxies` defines `type: tailscale` with persistent `state-dir: tailscale/default` inside the app's private data container (`tailscaled.state` persists node identity after first registration).
   - `dns.nameserver-policy` forwards `+.ts.net` and the private MagicDNS base domain to `tailscale://TAILSCALE`.
   - `rules` routes `100.64.0.0/10`, `fd7a:115c:a1e0::/48`, `ts.net`, and the private MagicDNS domain to `TAILNET` (`select` of `TAILSCALE` / `DIRECT`).
   - Headscale control-plane host and VLESS server IPs/domains are bypassed via `DIRECT` and `dns.fake-ip-filter` so outbound tunnel sockets never loop.
   - Because Mihomo's `type: tailscale` dials Headscale directly over protected sockets rather than an HTTP `CONNECT` proxy, custom DERP ports (e.g. `:8443`) are preserved and avoid the upstream Tailscale HTTP-proxy `:443` rewrite bug.
3. **Country Direct & Anti-DNS-Leak**:
   - Offline `geoip.metadb` (and optional `geosite.dat`) live alongside `config.yaml`.
   - `MehoYAMLConfigEditor` performs surgical section edits to `proxies`, `proxy-groups`, `rules`, and `dns.nameserver` (`#PROXY` suffix for Anti-DNS-Leak) while preserving custom user sections (`hosts`, `sniffer`, extra rules).
   - Country Direct switching (`CN / HK / TW / JP / SG / US / TH / MY / Global`) and rule toggles save `config.yaml` and hot-reload Mihomo without tearing down the TUN interface (`ReCreateTun` reuses unchanged TUN settings).

## 3. Platform Matrix

| Dimension | iOS / iPadOS (`ios/`) | Android (`android/`) |
|-----------|-----------------------|----------------------|
| VPN Engine | `NEPacketTunnelProvider` (`ios/MehoTunnel/`) | Foreground `VpnService` (`MehoVpnService.kt`, `specialUse`) |
| Core Binary | `MehoCore.xcframework` (`c-archive`) | `libmehocore.so` (`c-shared`, `arm64-v8a`, 16 KB page-aligned) |
| Anti-Loop | System utun exclusion + `NWPathMonitor` | `addDisallowedApplication(packageName)` + JNI `VpnService.protect(fd)` |
| Memory Gauge | Extension `phys_footprint` vs 50 MiB Jetsam ceiling (26 MiB Go soft limit) | Go core memory vs 50 MB gauge (36 MiB Go soft limit) |
| Data Directory | `<AppGroup>/Library/Application Support/meho/` | `<filesDir>/meho/` (`0600` for `config.yaml`) |
| Quick Toggle | Control Center `ControlWidget` + App Shortcuts | Quick Settings `MehoTileService` |
| Home Widget | `MehoDashboardWidget` (Small / Medium / Lock Screen) | `MehoWidgetProvider` (`RemoteViews`, Light/Dark adaptive) |
| Unit Tests | `ios/MehoTests/MehoTests.swift` | `android/app/src/test/.../MehoCoreLogicTest.kt` |

## 4. Privacy & Security Model

- `MehoPrivacyStore` / `MehoRedactor` (mirrored 1:1 in Swift and Kotlin) masks IPv4, IPv6, bracketed IPv6, URLs, domains, ports, UUIDs, Tailscale/Headscale keys (`tskey-*`, `nodekey:*`, etc.), and sensitive YAML keys by default.
- Tapping the eye icon temporarily reveals values; leaving the app (`scenePhase != .active` on iOS, `onStop()` on Android) immediately resets `isRevealed = false`.
- Home Screen widgets and Control Center / Quick Settings tiles display only friendly node/hostname labels and telemetry — never raw IPs, domains, ports, or credentials.

## 5. Device Provisioning & Troubleshooting Notes

- **First-Time Headscale Registration**:
  - Provide a valid Headscale pre-auth key in `auth-key` (or leave blank and tap the Tailscale Authorization banner URL that appears in the UI when `tsnet` emits a login URL).
  - Pre-auth keys with short TTLs (e.g. `1h`) must be used before expiry; once registered, `tailscale/default/` stores the persistent node key and subsequent reconnects do not require a new pre-auth key.
  - To re-register a device from scratch, use **Tailscale / Headscale → Reset Saved Keys** (`Clear tailscaled.state`) and supply a fresh pre-auth key or interactive approval.
- **Offline Geo Databases**:
  - Place `geoip.metadb` and `geosite.dat` in the platform's `meho/` directory, or tap the download button in the **ROUTING & GEOIP** header to fetch the latest `MetaCubeX/meta-rules-dat` releases.
- **Android VPN Switchover**:
  - Android permits only one active `VpnService`. If a standalone Tailscale or Mihomo client has **Always-on VPN** enabled, Android silently rejects `VpnService.prepare()` without showing a prompt; Meho detects fast silent rejection (`< 600ms`) and guides the user directly to `Settings.ACTION_VPN_SETTINGS` to disable the prior app's Always-on VPN first.
  - On first launch of an Android debug build provisioned via `adb`, `config.yaml` permissions stay `0600` inside app-private storage (`run-as com.keithxc.meho`) and staging copies under `/data/local/tmp` must always be removed immediately.

## 6. Private Distribution (TestFlight Internal Testing)

- Meho is intentionally **not published to the public App Store** (avoids App Store Guideline 5.4 Organization-account restriction for VPN apps and avoids public closed-source distribution conflicts with GPL-3.0 `mihomo`).
- Apple releases ship exclusively through **TestFlight Internal Testing** (`scripts/archive-testflight.sh --upload`):
  - `ExportOptions.plist` sets `testFlightInternalTestingOnly = true`, `manageAppVersionAndBuildNumber = false`.
  - `ios/MehoApp/Info.plist` sets `ITSAppUsesNonExemptEncryption = false` and `ios/Shared/PrivacyInfo.xcprivacy` declares Required Reason APIs across all three targets (`Meho`, `MehoTunnel`, `MehoWidgets`) so uploads enter **Ready to Test** (`InternalQA` automatic distribution group, 90-day build cycle) with zero manual clicks.
  - Increment `--build-number` on each new TestFlight upload (`MEHO_BUILD_NUMBER=2`, etc.).
