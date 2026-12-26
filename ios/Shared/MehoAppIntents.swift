import AppIntents
import Foundation
import NetworkExtension
import WidgetKit

/// Set-value intent backing the iOS 18+ Control Center VPN toggle (`ControlWidgetToggle`)
/// and Shortcuts automations. Executes directly in background without opening Meho.
struct SetMehoVPNIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Set Meho VPN"
    static var description = IntentDescription("Connect or disconnect the Meho VLESS + Tailscale tunnel.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Connected")
    var value: Bool

    init() {
        self.value = false
    }

    init(value: Bool) {
        self.value = value
    }

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.setConnected(value)
        return .result()
    }
}

/// One-tap toggle intent backing Home Screen interactive widgets, Action Button, and Shortcuts.
struct ToggleMehoVPNIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Meho VPN"
    static var description = IntentDescription("Toggle the Meho VPN tunnel on or off.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let mgr = await MehoWidgetSnapshotStore.loadTunnelManager()
        let active = mgr?.connection.status == .connected || mgr?.connection.status == .connecting
        try await MehoVPNIntentActions.setConnected(!active)
        return .result()
    }
}

/// Cycles live Mihomo routing mode (`Rule -> Global -> Direct -> Rule`) directly via tunnel IPC.
struct CycleMehoModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch Meho Routing Mode"
    static var description = IntentDescription("Cycle Meho routing mode between Rule, Global, and Direct.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let nextMode = try await MehoVPNIntentActions.cycleRoutingMode()
        return .result(value: nextMode.title)
    }
}

enum MehoVPNIntentError: LocalizedError {
    case notConfigured

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Open Meho once to install the VPN configuration."
        }
    }
}

enum MehoVPNIntentActions {
    static func setConnected(_ shouldConnect: Bool) async throws {
        guard let manager = await MehoWidgetSnapshotStore.loadTunnelManager() else {
            throw MehoVPNIntentError.notConfigured
        }
        var snap = MehoWidgetSnapshotStore.load()
        if shouldConnect {
            if !manager.isEnabled {
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await manager.loadFromPreferences()
            }
            try manager.connection.startVPNTunnel()
            snap.connected = true
            snap.statusText = "Connecting"
        } else {
            manager.connection.stopVPNTunnel()
            snap.connected = false
            snap.statusText = "Standby"
            snap.downSpeed = 0
            snap.upSpeed = 0
            snap.connectionsCount = 0
            snap.physFootprintBytes = 0
        }
        snap.updatedAt = Date()
        MehoWidgetSnapshotStore.save(snap)
        MehoWidgetSnapshotStore.reloadAllWidgets()
    }

    static func cycleRoutingMode() async throws -> RoutingMode {
        var snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        let order: [RoutingMode] = [.rule, .global, .direct]
        let idx = order.firstIndex(of: snap.routingMode) ?? 0
        let next = order[(idx + 1) % order.count]

        if let manager = await MehoWidgetSnapshotStore.loadTunnelManager(),
           manager.connection.status == .connected,
           let session = manager.connection as? NETunnelProviderSession,
           let payload = try? MehoIPCRequest.setMode(next).encoded() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                do {
                    try session.sendProviderMessage(payload) { _ in
                        continuation.resume()
                    }
                } catch {
                    continuation.resume()
                }
            }
        }
        snap.routingMode = next
        snap.updatedAt = Date()
        MehoWidgetSnapshotStore.save(snap)
        MehoWidgetSnapshotStore.reloadAllWidgets()
        return next
    }
}
