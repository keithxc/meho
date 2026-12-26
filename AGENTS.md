# AGENTS.md

Repository instructions for `miho` — a minimal iOS/iPadOS VPN client embedding the `MetaCubeX/mihomo` Go core (VLESS REALITY + self-hosted Tailscale/Headscale + rule-based routing) in a single `NEPacketTunnelProvider`.

## Non-Negotiable Rules

- **External build output (`mm4`)**: Resolve ALL build caches, `GOCACHE`, `GOMODCACHE`, `MihoCore.xcframework`, Xcode `DerivedData`, `.app`, `.xcarchive`, and `.ipa` outputs through `/Users/keith/mygit/tools/build-paths.py --project miho --checkout /Users/keith/mygit/miho` under `/Volumes/mm4_2t/data/mygit-build/miho/`. Never write build outputs into the source tree. Every `.app` / `.xcarchive` ancestor must end with `.noindex`.
- **Zero PII / Secrets in Git**: Never commit personal names, emails, Apple Developer Team IDs, physical device UDIDs, VLESS UUIDs/private keys, Headscale URLs, or pre-auth keys. Inject `MIHO_APPLE_TEAM`, `MIHO_BUNDLE_PREFIX`, and `MIHO_DEVICE` strictly via CLI arguments or environment variables.
- **Three-part versioning**: Always use `MAJOR.MINOR.PATCH` (`0.1.0`) everywhere (`project.yml`, `Info.plist`, tags, docs).
- **Modular file bounds**: Headers `<= 450` lines, source files `<= 600` lines, test files `<= 1000` lines. Verify with `python3 /Users/keith/mygit/tools/file-bounds-guard.py --repo miho`.
- **Shared UI Design System**: Follow `workspace/rules/UI_DESIGN_SYSTEM.md` — Lucide Icons (`24x24`, `1.75px` round stroke) and Silex-style concentric anchored option popovers.
- **iOS 50 MB Memory Budget**: PacketTunnel extension must cap Go memory (`debug.SetMemoryLimit`), compile Tailscale with `ts_omit_*` tags, disable `geo-auto-update` inside the extension, and avoid large in-memory rule bloat.

## Build & Install Commands

```bash
# 1. Build MihoCore.xcframework (Go c-archive for iOS arm64 + Simulator arm64)
./scripts/build-core.sh

# 2. Build for Simulator or Device
MIHO_APPLE_TEAM=<TEAM_ID> MIHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target simulator
MIHO_APPLE_TEAM=<TEAM_ID> MIHO_BUNDLE_PREFIX=<PREFIX> ./scripts/build-ios.sh --target device

# 3. Install & launch on connected physical iPad / iPhone
MIHO_APPLE_TEAM=<TEAM_ID> MIHO_BUNDLE_PREFIX=<PREFIX> MIHO_DEVICE=<UDID> ./scripts/install-pad.sh

# 4. Archive & upload to TestFlight Internal Testing
MIHO_APPLE_TEAM=<TEAM_ID> MIHO_BUNDLE_PREFIX=<PREFIX> ./scripts/archive-testflight.sh --upload
```
