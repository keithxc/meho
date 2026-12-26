import Foundation

struct MihoIPCRequest: Codable {
    let action: String
    var group: String?
    var proxy: String?
    var mode: String?
    var url: String?
    var timeout: Int?
    var sinceId: Int64?
    var limit: Int?

    static let status = MihoIPCRequest(action: "status")
    static let proxies = MihoIPCRequest(action: "proxies")
    static let reload = MihoIPCRequest(action: "reload")
    static let gc = MihoIPCRequest(action: "gc")
    static let clearLogs = MihoIPCRequest(action: "clear_logs")

    static func select(group: String, proxy: String) -> MihoIPCRequest {
        MihoIPCRequest(action: "select", group: group, proxy: proxy)
    }

    static func delay(proxy: String, url: String = MihoConstants.defaultDelayTestURL, timeout: Int = 5000) -> MihoIPCRequest {
        MihoIPCRequest(action: "delay", proxy: proxy, url: url, timeout: timeout)
    }

    static func setMode(_ mode: RoutingMode) -> MihoIPCRequest {
        MihoIPCRequest(action: "mode", mode: mode.rawValue)
    }

    static func logs(sinceId: Int64 = 0, limit: Int = 200) -> MihoIPCRequest {
        MihoIPCRequest(action: "logs", sinceId: sinceId, limit: limit)
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }
}
