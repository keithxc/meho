import Foundation
import NetworkExtension
import WidgetKit

/// Privacy-safe live telemetry snapshot persisted in the shared App Group for
/// Home Screen, Lock Screen, and Control Center widgets.
/// Contains friendly node labels and telemetry only — zero raw IPs, domains, ports, or keys.
struct MehoWidgetSnapshot: Codable, Equatable {
    var connected: Bool
    var statusText: String
    var routingMode: RoutingMode
    var countryLabel: String
    var activeProxyName: String
    var activeProxyDelayMs: Int
    var tailscaleHostname: String
    var tailscaleDelayMs: Int
    var downSpeed: Int64
    var upSpeed: Int64
    var downTotal: Int64
    var upTotal: Int64
    var connectionsCount: Int
    var uptimeSeconds: Int64
    var physFootprintBytes: UInt64
    var memoryLimitBytes: UInt64
    var updatedAt: Date

    var memoryRatio: Double {
        guard memoryLimitBytes > 0 else { return 0 }
        return min(max(Double(physFootprintBytes) / Double(memoryLimitBytes), 0), 1)
    }

    var shortCountryCode: String {
        let first = countryLabel.split(separator: " ").first.map(String.init) ?? countryLabel
        return first.isEmpty ? "Rule" : first
    }

    static let placeholder = MehoWidgetSnapshot(
        connected: true,
        statusText: "Connected",
        routingMode: .rule,
        countryLabel: "CN Direct",
        activeProxyName: "0-17p",
        activeProxyDelayMs: 164,
        tailscaleHostname: "17p-meho",
        tailscaleDelayMs: 9,
        downSpeed: 13_400,
        upSpeed: 6_200,
        downTotal: 42_500_000,
        upTotal: 11_800_000,
        connectionsCount: 8,
        uptimeSeconds: 1_542,
        physFootprintBytes: 15_800_000,
        memoryLimitBytes: MehoConstants.memoryHardLimitBytes,
        updatedAt: Date()
    )

    static func fallbackFromConfig(connected: Bool = false) -> MehoWidgetSnapshot {
        let yaml = (try? String(contentsOf: MehoPaths.configFileURL, encoding: .utf8)) ?? ""
        let parsed = MehoYAMLConfigEditor.parseNodes(from: yaml)
        let switches = MehoYAMLConfigEditor.detectSwitches(from: yaml)
        let proxyName = MehoRedactor.redactText(parsed.vless.first?.name ?? "PROXY")
        let tsHost = parsed.tailscale?.hostname ?? "tailnet"
        return MehoWidgetSnapshot(
            connected: connected,
            statusText: connected ? "Connected" : "Standby",
            routingMode: .rule,
            countryLabel: switches.countryMode.shortLabel,
            activeProxyName: proxyName,
            activeProxyDelayMs: 0,
            tailscaleHostname: tsHost,
            tailscaleDelayMs: 0,
            downSpeed: 0,
            upSpeed: 0,
            downTotal: 0,
            upTotal: 0,
            connectionsCount: 0,
            uptimeSeconds: 0,
            physFootprintBytes: 0,
            memoryLimitBytes: MehoConstants.memoryHardLimitBytes,
            updatedAt: Date()
        )
    }
}

enum MehoWidgetSnapshotStore {
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func load() -> MehoWidgetSnapshot {
        guard let data = try? Data(contentsOf: MehoPaths.widgetSnapshotFileURL),
              let snap = try? decoder.decode(MehoWidgetSnapshot.self, from: data) else {
            return MehoWidgetSnapshot.fallbackFromConfig()
        }
        return snap
    }

    static func save(_ snapshot: MehoWidgetSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        try? FileManager.default.createDirectory(at: MehoPaths.homeDirURL, withIntermediateDirectories: true)
        try? data.write(to: MehoPaths.widgetSnapshotFileURL, options: .atomic)
    }

    static func reloadAllWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: MehoConstants.dashboardWidgetKind)
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadControls(ofKind: MehoConstants.vpnControlKind)
            ControlCenter.shared.reloadControls(ofKind: MehoConstants.modeControlKind)
        }
    }

    /// Queries the live NEVPNConnection status and, when connected, fetches fresh status IPC
    /// from the PacketTunnelProvider so widgets and Control Center never show stale state.
    static func loadLiveSnapshot() async -> MehoWidgetSnapshot {
        var snap = load()
        guard let mgr = await loadTunnelManager() else {
            snap.connected = false
            snap.statusText = "Not Configured"
            return snap
        }
        let status = mgr.connection.status
        switch status {
        case .connected:
            snap.connected = true
            snap.statusText = "Connected"
            if let live = await queryLiveStatus(session: mgr.connection as? NETunnelProviderSession) {
                snap.routingMode = live.routingMode
                snap.downSpeed = live.downSpeed
                snap.upSpeed = live.upSpeed
                snap.downTotal = live.downTotal
                snap.upTotal = live.upTotal
                snap.connectionsCount = live.connectionsCount
                snap.uptimeSeconds = live.uptimeSeconds
                snap.physFootprintBytes = live.physFootprintBytes ?? snap.physFootprintBytes
                snap.memoryLimitBytes = live.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes
                snap.updatedAt = Date()
                save(snap)
            }
        case .connecting, .reasserting:
            snap.connected = true
            snap.statusText = "Connecting"
        case .disconnecting:
            snap.connected = false
            snap.statusText = "Disconnecting"
        default:
            snap.connected = false
            snap.statusText = "Standby"
            snap.downSpeed = 0
            snap.upSpeed = 0
            snap.connectionsCount = 0
            snap.physFootprintBytes = 0
        }
        return snap
    }

    static func loadTunnelManager() async -> NETunnelProviderManager? {
        guard let managers = try? await NETunnelProviderManager.loadAllFromPreferences() else {
            return nil
        }
        return managers.first(where: {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == MehoConstants.tunnelBundleID
        }) ?? managers.first
    }

    private static func queryLiveStatus(session: NETunnelProviderSession?) async -> TunnelStatus? {
        guard let session, let payload = try? MehoIPCRequest.status.encoded() else { return nil }
        return await withCheckedContinuation { continuation in
            var resumed = false
            let lock = NSLock()
            func finish(_ value: TunnelStatus?) {
                lock.lock()
                defer { lock.unlock() }
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: value)
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.2) {
                finish(nil)
            }
            do {
                try session.sendProviderMessage(payload) { data in
                    let decoded = data.flatMap { try? JSONDecoder().decode(TunnelStatus.self, from: $0) }
                    finish(decoded)
                }
            } catch {
                finish(nil)
            }
        }
    }
}
