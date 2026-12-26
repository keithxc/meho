# Miho

Minimal native iOS/iPadOS VPN client wrapping the [MetaCubeX/mihomo](https://github.com/MetaCubeX/mihomo) Go core inside a single `NEPacketTunnelProvider`.

Designed for running **VLESS REALITY** (split-routed public proxy) and **self-hosted Tailscale / Headscale** (`type: tailscale` via embedded `tsnet` + `tailscale://` MagicDNS) simultaneously within iOS's single-VPN slot, distributed privately via Xcode or TestFlight Internal Testing.

## Architecture

- **`go/` (`MihoCore.xcframework`)**: Cross-compiled `c-archive` static library embedding `mihomo v1.19.36` with `with_gvisor` and `ts_omit_*` Tailscale slimming tags. Normalizes Mihomo YAML for iOS PacketTunnel (`tun.file-descriptor`, `stack: gvisor`, `auto-route: false`, `auto-detect-interface: false`, `geo-auto-update: false`, App Group `state-dir`), caps Go memory via `debug.SetMemoryLimit`, and exposes a C99 JSON RPC bridge.
- **`ios/MihoTunnel/`**: `NEPacketTunnelProvider` extension that configures IPv4/IPv6 TUN + DNS settings matching Mihomo's fake-ip range, passes a `dup()`ed utun file descriptor to `MihoCore`, forwards `NWPathMonitor` network transitions, and serves in-process IPC (`handleAppMessage`) including live `phys_footprint` diagnostics.
- **`ios/MihoApp/`**: Responsive SwiftUI interface for iPadOS and iOS featuring Lucide icons, anchored option popovers, live traffic & 50 MB memory budget gauge, proxy/node selector + latency tests, YAML/URL/file import, a VLESS + Headscale Quick Setup generator, and live log tailing with Headscale auth URL detection.

## Quick Start

All build artifacts are written to the external mygit build root via `tools/build-paths.py`.

```bash
./scripts/build-core.sh --slices device
MIHO_APPLE_TEAM=<TEAM_ID> MIHO_BUNDLE_PREFIX=<BUNDLE_PREFIX> MIHO_DEVICE=<UDID> ./scripts/install-pad.sh
```

## License

GPL-3.0-or-later (compatible with `MetaCubeX/mihomo`). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
