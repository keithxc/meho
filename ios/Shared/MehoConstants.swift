import Foundation

enum MehoConstants {
    static let appVersion = "0.1.0"
    static let memoryHardLimitBytes: UInt64 = 50 * 1024 * 1024
    static let goMemoryBudgetBytes: Int64 = 26 * 1024 * 1024
    static let defaultDelayTestURL = "https://www.gstatic.com/generate_204"
    static let dashboardWidgetKind = "MehoDashboardWidget"
    static let vpnControlKind = "MehoVPNControlWidget"
    static let proxyControlKind = "MehoProxyControlWidget"
    static let tailnetControlKind = "MehoTailnetControlWidget"
    static let modeControlKind = "MehoModeControlWidget"

    static var appBundleID: String {
        let id = Bundle.main.bundleIdentifier ?? "com.example.meho"
        if id.hasSuffix(".tunnel") {
            return String(id.dropLast(".tunnel".count))
        }
        if id.hasSuffix(".widgets") {
            return String(id.dropLast(".widgets".count))
        }
        return id
    }

    static var tunnelBundleID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "MehoTunnelBundleIdentifier") as? String,
           !configured.isEmpty, !configured.contains("$(") {
            return configured
        }
        return "\(appBundleID).tunnel"
    }

    static var appGroupID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "MehoAppGroupIdentifier") as? String,
           !configured.isEmpty, !configured.contains("$(") {
            return configured
        }
        return "group.\(appBundleID)"
    }
}
