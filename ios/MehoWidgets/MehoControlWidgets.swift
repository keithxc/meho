import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct MehoVPNControlValue: Equatable {
    let connected: Bool
    let subtitle: String
}

@available(iOS 18.0, *)
struct MehoVPNControlProvider: ControlValueProvider {
    var previewValue: MehoVPNControlValue {
        MehoVPNControlValue(connected: true, subtitle: "Rule · 0-17p")
    }

    func currentValue() async throws -> MehoVPNControlValue {
        let snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        let sub = snap.connected
            ? "\(snap.routingMode.title) · \(snap.activeProxyName)"
            : "Standby"
        return MehoVPNControlValue(connected: snap.connected, subtitle: sub)
    }
}

/// Control Center / Lock Screen / Action Button one-tap VPN toggle.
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
                    isOn ? "Meho On" : "Meho Off",
                    systemImage: isOn ? "network.badge.shield.half.filled" : "network"
                )
            }
            .tint(MehoTheme.accent)
        }
        .displayName("Meho VPN")
        .description("Toggle Meho VLESS + Tailscale single tunnel from Control Center or Lock Screen.")
    }
}

@available(iOS 18.0, *)
struct MehoModeControlValue: Equatable {
    let mode: RoutingMode
    let connected: Bool
}

@available(iOS 18.0, *)
struct MehoModeControlProvider: ControlValueProvider {
    var previewValue: MehoModeControlValue {
        MehoModeControlValue(mode: .rule, connected: true)
    }

    func currentValue() async throws -> MehoModeControlValue {
        let snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        return MehoModeControlValue(mode: snap.routingMode, connected: snap.connected)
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
                Label(value.mode.title, systemImage: symbol(for: value.mode))
            }
            .tint(value.connected ? MehoTheme.accent : .secondary)
        }
        .displayName("Meho Mode")
        .description("Cycle Meho routing mode between Rule, Global, and Direct.")
    }

    private func symbol(for mode: RoutingMode) -> String {
        switch mode {
        case .rule: return "slider.horizontal.3"
        case .global: return "globe"
        case .direct: return "bolt.fill"
        }
    }
}
