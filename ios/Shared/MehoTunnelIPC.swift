import Foundation

struct MehoIPCRequest: Codable {
    let action: String
    var group: String?
    var proxy: String?
    var mode: String?
    var url: String?
    var timeout: Int?
    var sinceId: Int64?
    var limit: Int?

    static let status = MehoIPCRequest(action: "status")
    static let proxies = MehoIPCRequest(action: "proxies")
    static let reload = MehoIPCRequest(action: "reload")
    static let gc = MehoIPCRequest(action: "gc")
    static let clearLogs = MehoIPCRequest(action: "clear_logs")

    static func select(group: String, proxy: String) -> MehoIPCRequest {
        MehoIPCRequest(action: "select", group: group, proxy: proxy)
    }

    static func delay(proxy: String, url: String = MehoConstants.defaultDelayTestURL, timeout: Int = 5000) -> MehoIPCRequest {
        MehoIPCRequest(action: "delay", proxy: proxy, url: url, timeout: timeout)
    }

    static func setMode(_ mode: RoutingMode) -> MehoIPCRequest {
        MehoIPCRequest(action: "mode", mode: mode.rawValue)
    }

    static func logs(sinceId: Int64 = 0, limit: Int = 200) -> MehoIPCRequest {
        MehoIPCRequest(action: "logs", sinceId: sinceId, limit: limit)
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }
}
