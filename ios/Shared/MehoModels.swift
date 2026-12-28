import Foundation

enum RoutingMode: String, CaseIterable, Identifiable, Codable {
    case rule
    case global
    case direct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rule: return "Rule"
        case .global: return "Global"
        case .direct: return "Direct"
        }
    }

    var subtitle: String {
        switch self {
        case .rule: return "Split traffic across VLESS, Tailscale, and Direct"
        case .global: return "Route all non-LAN traffic through proxy"
        case .direct: return "Bypass proxy rules and send traffic direct"
        }
    }
}

struct TunSettingsResponse: Codable {
    let ok: Bool
    let error: String?
    let inet4: String?
    let inet4Mask: String?
    let inet4Prefix: Int?
    let inet6: String?
    let inet6Prefix: Int?
    let dnsServer: String?
    let mtu: Int?
    let tailscaleProxies: [String]?
    let proxyEnabled: Bool?
    let tailnetEnabled: Bool?
    let splitTunnel: Bool?
    let tailnetDomains: [String]?
}

struct TunnelStatus: Codable, Equatable {
    let ok: Bool
    let running: Bool
    let mode: String
    let mihomoVersion: String
    let uptimeSeconds: Int64
    let upSpeed: Int64
    let downSpeed: Int64
    let upTotal: Int64
    let downTotal: Int64
    let connectionsCount: Int
    let goMemoryBytes: UInt64
    let physFootprintBytes: UInt64?
    let memoryLimitBytes: UInt64?
    let tailscaleProxies: [String]?
    let tailscaleAuthUrl: String?
    let tailscaleNote: String?
    let proxyEnabled: Bool?
    let tailnetEnabled: Bool?
    let splitTunnel: Bool?
    let lastError: String?

    var routingMode: RoutingMode {
        RoutingMode(rawValue: mode.lowercased()) ?? .rule
    }

    static let idle = TunnelStatus(
        ok: true,
        running: false,
        mode: "rule",
        mihomoVersion: "v1.19.36",
        uptimeSeconds: 0,
        upSpeed: 0,
        downSpeed: 0,
        upTotal: 0,
        downTotal: 0,
        connectionsCount: 0,
        goMemoryBytes: 0,
        physFootprintBytes: 0,
        memoryLimitBytes: MehoConstants.memoryHardLimitBytes,
        tailscaleProxies: [],
        tailscaleAuthUrl: nil,
        tailscaleNote: nil,
        proxyEnabled: false,
        tailnetEnabled: false,
        splitTunnel: false,
        lastError: nil
    )
}

struct ProxyItem: Codable, Identifiable, Equatable {
    let name: String
    let type: String
    let now: String?
    let all: [String]?
    let alive: Bool
    let delay: Int
    let selectable: Bool
    let isGroup: Bool

    var id: String { name }
}

struct ProxiesResponse: Codable {
    let ok: Bool
    let error: String?
    let groups: [ProxyItem]?
    let nodes: [ProxyItem]?
}

struct DelayResponse: Codable {
    let ok: Bool
    let proxy: String?
    let delay: Int?
    let error: String?
}

struct LogEntry: Codable, Identifiable, Equatable {
    let id: Int64
    let timestamp: String
    let level: String
    let message: String
}

struct LogsResponse: Codable {
    let ok: Bool
    let error: String?
    let entries: [LogEntry]?
    let tailscaleAuthUrl: String?
    let tailscaleNote: String?
}

struct BasicResponse: Codable {
    let ok: Bool
    let error: String?
    let mode: String?
    let goMemoryBytes: UInt64?
}

struct QuickSetupInput: Equatable {
    var vlessURI: String = ""
    var tailscaleEnabled: Bool = true
    var headscaleControlURL: String = ""
    var headscaleAuthKey: String = ""
    var tailscaleHostname: String = "ipad-meho"
    var tailscaleBaseDomain: String = "example.com"
    var acceptRoutes: Bool = true
    var exitNode: String = ""
    var useGeoIPCN: Bool = false
}

enum MehoFormat {
    static func bytes(_ value: Int64) -> String {
        let b = Double(max(value, 0))
        if b < 1024 { return "\(Int(b)) B" }
        if b < 1024 * 1024 { return String(format: "%.1f KB", b / 1024) }
        if b < 1024 * 1024 * 1024 { return String(format: "%.1f MB", b / (1024 * 1024)) }
        return String(format: "%.2f GB", b / (1024 * 1024 * 1024))
    }

    static func speed(_ bytesPerSecond: Int64) -> String {
        "\(bytes(bytesPerSecond))/s"
    }

    static func megabytes(_ value: UInt64) -> String {
        String(format: "%.1f MB", Double(value) / (1024.0 * 1024.0))
    }

    static func uptime(_ seconds: Int64) -> String {
        let s = max(seconds, 0)
        let hours = s / 3600
        let minutes = (s % 3600) / 60
        let secs = s % 60
        if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, minutes, secs)
        }
        return String(format: "%02dm %02ds", minutes, secs)
    }
}
