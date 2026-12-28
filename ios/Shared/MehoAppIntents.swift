import AppIntents
import Foundation
import NetworkExtension
import WidgetKit

/// Set-value intent backing the iOS 18+ Control Center VPN toggle (`ControlWidgetToggle`)
/// and Shortcuts automations. Restores the user's last active plane combination when turned on.
struct SetMehoVPNIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Set Meho VPN"
    static var description = IntentDescription("Connect or disconnect the Meho tunnel using your last active Proxy/Tailnet planes.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Connected")
    var value: Bool

    init() { self.value = false }
    init(value: Bool) { self.value = value }

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.setConnected(value)
        return .result()
    }
}

/// Independent Proxy plane SetValueIntent for Control Center and Shortcuts.
struct SetMehoProxyIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Set Meho Proxy"
    static var description = IntentDescription("Enable or disable the Proxy (VLESS) plane independently of Tailnet.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Proxy Enabled")
    var value: Bool

    init() { self.value = false }
    init(value: Bool) { self.value = value }

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.setPlane(proxy: value, tailnet: nil)
        return .result()
    }
}

/// Independent Tailnet plane SetValueIntent for Control Center and Shortcuts.
struct SetMehoTailnetIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Set Meho Tailnet"
    static var description = IntentDescription("Enable or disable the Tailnet (Headscale/Tailscale) plane independently of Proxy.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Tailnet Enabled")
    var value: Bool

    init() { self.value = false }
    init(value: Bool) { self.value = value }

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.setPlane(proxy: nil, tailnet: value)
        return .result()
    }
}

/// One-tap toggle intent backing Small Home Screen interactive widget, Action Button, and Shortcuts.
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

/// One-tap independent Proxy plane toggle for Home Screen widgets and Shortcuts.
struct ToggleMehoProxyIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Meho Proxy"
    static var description = IntentDescription("Toggle the Proxy (VLESS) plane without turning off Tailnet.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.togglePlane(.proxy)
        return .result()
    }
}

/// One-tap independent Tailnet plane toggle for Home Screen widgets and Shortcuts.
struct ToggleMehoTailnetIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Meho Tailnet"
    static var description = IntentDescription("Toggle the Tailnet (Headscale/Tailscale) plane independently.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await MehoVPNIntentActions.togglePlane(.tailnet)
        return .result()
    }
}

/// Cycles live Mihomo routing mode (`Rule -> Global -> Direct -> Rule`) when Proxy is active.
struct CycleMehoModeIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch Meho Routing Mode"
    static var description = IntentDescription("Cycle Meho Proxy routing mode between Rule, Global, and Direct.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        let nextMode = try await MehoVPNIntentActions.cycleRoutingMode()
        return .result(value: nextMode.title)
    }
}

enum MehoPlaneKind {
    case proxy
    case tailnet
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
        var planes = MehoPlaneStore.load()
        if shouldConnect {
            planes.restoreLastActive()
            try await applyPlanes(planes)
        } else {
            planes.setPlanes(proxy: false, tailnet: false)
            try await applyPlanes(planes)
        }
    }

    static func togglePlane(_ kind: MehoPlaneKind) async throws {
        let mgr = await MehoWidgetSnapshotStore.loadTunnelManager()
        let active = mgr?.connection.status == .connected || mgr?.connection.status == .connecting
        let stored = MehoPlaneStore.load()
        let curProxy = active && stored.proxyEnabled
        let curTailnet = active && stored.tailnetEnabled
        switch kind {
        case .proxy:
            try await setPlane(proxy: !curProxy, tailnet: curTailnet)
        case .tailnet:
            try await setPlane(proxy: curProxy, tailnet: !curTailnet)
        }
    }

    static func setPlane(proxy: Bool?, tailnet: Bool?) async throws {
        let mgr = await MehoWidgetSnapshotStore.loadTunnelManager()
        let active = mgr?.connection.status == .connected || mgr?.connection.status == .connecting
        var planes = MehoPlaneStore.load()
        let curProxy = active && planes.proxyEnabled
        let curTailnet = active && planes.tailnetEnabled
        planes.setPlanes(proxy: proxy ?? curProxy, tailnet: tailnet ?? curTailnet)
        try await applyPlanes(planes)
    }

    static func applyPlanes(_ planes: MehoPlaneState) async throws {
        guard let manager = await MehoWidgetSnapshotStore.loadTunnelManager() else {
            throw MehoVPNIntentError.notConfigured
        }
        MehoPlaneStore.save(planes)
        var snap = MehoWidgetSnapshotStore.load()
        let status = manager.connection.status

        if !planes.isAnyEnabled {
            manager.connection.stopVPNTunnel()
            snap.connected = false
            snap.proxyEnabled = false
            snap.tailnetEnabled = false
            snap.splitTunnel = false
            snap.statusText = "Standby"
            snap.downSpeed = 0
            snap.upSpeed = 0
            snap.connectionsCount = 0
            snap.physFootprintBytes = 0
        } else if status == .connected,
                  let session = manager.connection as? NETunnelProviderSession,
                  let payload = try? MehoIPCRequest.reload.encoded() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                do {
                    try session.sendProviderMessage(payload) { _ in
                        continuation.resume()
                    }
                } catch {
                    continuation.resume()
                }
            }
            snap.connected = true
            snap.proxyEnabled = planes.proxyEnabled
            snap.tailnetEnabled = planes.tailnetEnabled
            snap.splitTunnel = planes.isSplitTunnel
            snap.statusText = planes.connectedTitle
        } else {
            if !manager.isEnabled {
                manager.isEnabled = true
                try await manager.saveToPreferences()
                try await manager.loadFromPreferences()
            }
            try manager.connection.startVPNTunnel()
            snap.connected = true
            snap.proxyEnabled = planes.proxyEnabled
            snap.tailnetEnabled = planes.tailnetEnabled
            snap.splitTunnel = planes.isSplitTunnel
            snap.statusText = "Connecting"
        }

        snap.updatedAt = Date()
        MehoWidgetSnapshotStore.save(snap)
        MehoWidgetSnapshotStore.reloadAllWidgets()
    }

    static func cycleRoutingMode() async throws -> RoutingMode {
        var snap = await MehoWidgetSnapshotStore.loadLiveSnapshot()
        if snap.connected && !snap.proxyEnabled {
            return snap.routingMode
        }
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
