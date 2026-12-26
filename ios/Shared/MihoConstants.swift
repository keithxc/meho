import Foundation

enum MihoConstants {
    static let appVersion = "0.1.0"
    static let memoryHardLimitBytes: UInt64 = 50 * 1024 * 1024
    static let goMemoryBudgetBytes: Int64 = 26 * 1024 * 1024
    static let defaultDelayTestURL = "https://www.gstatic.com/generate_204"

    static var appBundleID: String {
        let id = Bundle.main.bundleIdentifier ?? "com.example.miho"
        if id.hasSuffix(".tunnel") {
            return String(id.dropLast(".tunnel".count))
        }
        return id
    }

    static var tunnelBundleID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "MihoTunnelBundleIdentifier") as? String,
           !configured.isEmpty, !configured.contains("$(") {
            return configured
        }
        return "\(appBundleID).tunnel"
    }

    static var appGroupID: String {
        if let configured = Bundle.main.object(forInfoDictionaryKey: "MihoAppGroupIdentifier") as? String,
           !configured.isEmpty, !configured.contains("$(") {
            return configured
        }
        return "group.\(appBundleID)"
    }
}
