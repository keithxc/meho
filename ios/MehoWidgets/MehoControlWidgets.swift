import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct MehoVPNControlValue: Equatable {
    let connected: Bool
    let proxyEnabled: Bool
    let tailnetEnabled: Bool
    let label: String
}

@available(iOS 18.0, *)
struct MehoVPNControlProvider: ControlValueProvider {
    var previewValue: MehoVPNControlValue {
        MehoVPNControlValue(connected: true, proxyEnabled: true, tailnetEnabled: true, label: "Proxy · Tailnet")
    }

    func currentValue() async throws -> MehoVPNControlValue {
        let snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        return MehoVPNControlValue(
            connected: snap.connected,
            proxyEnabled: snap.proxyEnabled,
            tailnetEnabled: snap.tailnetEnabled,
            label: snap.connected ? snap.planeSummary : "Meho Off"
        )
    }
}

/// Control Center / Lock Screen / Action Button one-tap VPN toggle showing live dual-plane status.
@available(iOS 18.0, *)
struct MehoVPNControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: MehoConstants.vpnControlKind,
            provider: MehoVPNControlProvider()
        ) { value in
            ControlWidgetToggle(
                "Meho VPN",
                isOn: value.connected,
                action: SetMehoVPNIntent()
            ) { isOn in
                Label(
                    isOn ? value.label : "Meho Off",
                    systemImage: isOn ? "network.badge.shield.half.filled" : "network"
                )
            }
            .tint(MehoTheme.accent)
        }
        .displayName("Meho VPN")
        .description("Toggle Meho using your last active Proxy/Tailnet plane combination.")
    }
}

/// Dedicated Control Center toggle for the Proxy (VLESS) plane.
@available(iOS 18.0, *)
struct MehoProxyControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: MehoConstants.proxyControlKind,
            provider: MehoVPNControlProvider()
        ) { value in
            ControlWidgetToggle(
                "Meho Proxy",
                isOn: value.proxyEnabled,
                action: SetMehoProxyIntent()
            ) { isOn in
                Label(
                    isOn ? "Proxy On" : "Proxy Off",
                    systemImage: "globe"
                )
            }
            .tint(MehoTheme.accent)
        }
        .displayName("Meho Proxy")
        .description("Toggle the Proxy (VLESS) plane independently of Tailnet.")
    }
}

/// Dedicated Control Center toggle for the Tailnet (Headscale/Tailscale) plane.
@available(iOS 18.0, *)
struct MehoTailnetControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: MehoConstants.tailnetControlKind,
            provider: MehoVPNControlProvider()
        ) { value in
            ControlWidgetToggle(
                "Meho Tailnet",
                isOn: value.tailnetEnabled,
                action: SetMehoTailnetIntent()
            ) { isOn in
                Label(
                    isOn ? (value.proxyEnabled ? "Tailnet On" : "Tailnet · Split") : "Tailnet Off",
                    systemImage: "network"
                )
            }
            .tint(MehoTheme.accent)
        }
        .displayName("Meho Tailnet")
        .description("Toggle Tailnet independently; uses OS split-tunnel when Proxy is off.")
    }
}

@available(iOS 18.0, *)
struct MehoModeControlValue: Equatable {
    let mode: RoutingMode
    let proxyActive: Bool
    let splitTunnel: Bool
}

@available(iOS 18.0, *)
struct MehoModeControlProvider: ControlValueProvider {
    var previewValue: MehoModeControlValue {
        MehoModeControlValue(mode: .rule, proxyActive: true, splitTunnel: false)
    }

    func currentValue() async throws -> MehoModeControlValue {
        let snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        return MehoModeControlValue(
            mode: snap.routingMode,
            proxyActive: snap.proxyEnabled,
            splitTunnel: snap.splitTunnel
        )
    }
}

/// Control Center one-tap routing mode switcher (`Rule -> Global -> Direct`).
@available(iOS 18.0, *)
struct MehoModeControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: MehoConstants.modeControlKind,
            provider: MehoModeControlProvider()
        ) { value in
            ControlWidgetButton(action: CycleMehoModeIntent()) {
                Label(
                    value.splitTunnel ? "Split" : value.mode.title,
                    systemImage: value.splitTunnel ? "network" : symbol(for: value.mode)
                )
            }
            .tint(value.proxyActive ? MehoTheme.accent : .secondary)
        }
        .displayName("Meho Mode")
        .description("Cycle Meho Proxy routing mode between Rule, Global, and Direct.")
    }

    private func symbol(for mode: RoutingMode) -> String {
        switch mode {
        case .rule: return "slider.horizontal.3"
        case .global: return "globe"
        case .direct: return "bolt.fill"
        }
    }
}
