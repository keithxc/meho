import Foundation
import NetworkExtension
import WidgetKit

/// Privacy-safe live telemetry snapshot persisted in the shared App Group for
/// Home Screen, Lock Screen, and Control Center widgets.
/// Contains friendly node labels and telemetry only — zero raw IPs, domains, ports, or keys.
struct MehoWidgetSnapshot: Codable, Equatable {
    var connected: Bool
    var proxyEnabled: Bool
    var tailnetEnabled: Bool
    var splitTunnel: Bool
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

    var planeSummary: String {
        guard connected else { return "Standby" }
        switch (proxyEnabled, tailnetEnabled) {
        case (true, true): return "Proxy · Tailnet"
        case (false, true): return "Tailnet · Split"
        case (true, false): return "Proxy Only"
        case (false, false): return "Standby"
        }
    }

    init(
        connected: Bool,
        proxyEnabled: Bool,
        tailnetEnabled: Bool,
        splitTunnel: Bool,
        statusText: String,
        routingMode: RoutingMode,
        countryLabel: String,
        activeProxyName: String,
        activeProxyDelayMs: Int,
        tailscaleHostname: String,
        tailscaleDelayMs: Int,
        downSpeed: Int64,
        upSpeed: Int64,
        downTotal: Int64,
        upTotal: Int64,
        connectionsCount: Int,
        uptimeSeconds: Int64,
        physFootprintBytes: UInt64,
        memoryLimitBytes: UInt64,
        updatedAt: Date
    ) {
        self.connected = connected
        self.proxyEnabled = proxyEnabled
        self.tailnetEnabled = tailnetEnabled
        self.splitTunnel = splitTunnel
        self.statusText = statusText
        self.routingMode = routingMode
        self.countryLabel = countryLabel
        self.activeProxyName = activeProxyName
        self.activeProxyDelayMs = activeProxyDelayMs
        self.tailscaleHostname = tailscaleHostname
        self.tailscaleDelayMs = tailscaleDelayMs
        self.downSpeed = downSpeed
        self.upSpeed = upSpeed
        self.downTotal = downTotal
        self.upTotal = upTotal
        self.connectionsCount = connectionsCount
        self.uptimeSeconds = uptimeSeconds
        self.physFootprintBytes = physFootprintBytes
        self.memoryLimitBytes = memoryLimitBytes
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let conn = try c.decode(Bool.self, forKey: .connected)
        self.connected = conn
        self.proxyEnabled = try c.decodeIfPresent(Bool.self, forKey: .proxyEnabled) ?? conn
        self.tailnetEnabled = try c.decodeIfPresent(Bool.self, forKey: .tailnetEnabled) ?? conn
        self.splitTunnel = try c.decodeIfPresent(Bool.self, forKey: .splitTunnel) ?? (!self.proxyEnabled && self.tailnetEnabled)
        self.statusText = try c.decode(String.self, forKey: .statusText)
        self.routingMode = try c.decode(RoutingMode.self, forKey: .routingMode)
        self.countryLabel = try c.decode(String.self, forKey: .countryLabel)
        self.activeProxyName = try c.decode(String.self, forKey: .activeProxyName)
        self.activeProxyDelayMs = try c.decode(Int.self, forKey: .activeProxyDelayMs)
        self.tailscaleHostname = try c.decode(String.self, forKey: .tailscaleHostname)
        self.tailscaleDelayMs = try c.decode(Int.self, forKey: .tailscaleDelayMs)
        self.downSpeed = try c.decode(Int64.self, forKey: .downSpeed)
        self.upSpeed = try c.decode(Int64.self, forKey: .upSpeed)
        self.downTotal = try c.decode(Int64.self, forKey: .downTotal)
        self.upTotal = try c.decode(Int64.self, forKey: .upTotal)
        self.connectionsCount = try c.decode(Int.self, forKey: .connectionsCount)
        self.uptimeSeconds = try c.decode(Int64.self, forKey: .uptimeSeconds)
        self.physFootprintBytes = try c.decode(UInt64.self, forKey: .physFootprintBytes)
        self.memoryLimitBytes = try c.decode(UInt64.self, forKey: .memoryLimitBytes)
        self.updatedAt = try c.decode(Date.self, forKey: .updatedAt)
    }

    static let placeholder = MehoWidgetSnapshot(
        connected: true,
        proxyEnabled: true,
        tailnetEnabled: true,
        splitTunnel: false,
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
        let planes = MehoPlaneStore.load()
        let proxyOn = connected && planes.proxyEnabled
        let tailnetOn = connected && planes.tailnetEnabled
        let proxyName = MehoRedactor.redactText(parsed.vless.first?.name ?? "PROXY")
        let tsHost = parsed.tailscale?.hostname ?? "tailnet"
        return MehoWidgetSnapshot(
            connected: connected,
            proxyEnabled: proxyOn,
            tailnetEnabled: tailnetOn,
            splitTunnel: !proxyOn && tailnetOn,
            statusText: connected ? planes.connectedTitle : "Standby",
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
            ControlCenter.shared.reloadControls(ofKind: MehoConstants.proxyControlKind)
            ControlCenter.shared.reloadControls(ofKind: MehoConstants.tailnetControlKind)
            ControlCenter.shared.reloadControls(ofKind: MehoConstants.modeControlKind)
        }
    }

    /// Queries the live NEVPNConnection status and, when connected, fetches fresh status IPC
    /// from the PacketTunnelProvider so widgets and Control Center never show stale state.
    static func loadLiveSnapshot() async -> MehoWidgetSnapshot {
        var snap = load()
        guard let mgr = await loadTunnelManager() else {
            snap.connected = false
            snap.proxyEnabled = false
            snap.tailnetEnabled = false
            snap.splitTunnel = false
            snap.statusText = "Not Configured"
            return snap
        }
        let planes = MehoPlaneStore.load()
        let status = mgr.connection.status
        switch status {
        case .connected:
            snap.connected = true
            snap.proxyEnabled = planes.proxyEnabled
            snap.tailnetEnabled = planes.tailnetEnabled
            snap.splitTunnel = planes.isSplitTunnel
            snap.statusText = planes.connectedTitle
            if let live = await queryLiveStatus(session: mgr.connection as? NETunnelProviderSession) {
                snap.routingMode = live.routingMode
                snap.proxyEnabled = live.proxyEnabled ?? planes.proxyEnabled
                snap.tailnetEnabled = live.tailnetEnabled ?? planes.tailnetEnabled
                snap.splitTunnel = live.splitTunnel ?? (!snap.proxyEnabled && snap.tailnetEnabled)
                var livePlanes = planes
                livePlanes.proxyEnabled = snap.proxyEnabled
                livePlanes.tailnetEnabled = snap.tailnetEnabled
                snap.statusText = livePlanes.connectedTitle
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
            snap.proxyEnabled = planes.proxyEnabled
            snap.tailnetEnabled = planes.tailnetEnabled
            snap.splitTunnel = planes.isSplitTunnel
            snap.statusText = "Connecting"
        case .disconnecting:
            snap.connected = false
            snap.proxyEnabled = false
            snap.tailnetEnabled = false
            snap.splitTunnel = false
            snap.statusText = "Disconnecting"
        default:
            snap.connected = false
            snap.proxyEnabled = false
            snap.tailnetEnabled = false
            snap.splitTunnel = false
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
