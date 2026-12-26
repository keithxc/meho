import Foundation

enum CountryDirectMode: String, CaseIterable, Identifiable, Codable {
    case cn
    case hk
    case tw
    case jp
    case sg
    case us
    case th
    case my
    case none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cn: return "China (CN)"
        case .hk: return "Hong Kong (HK)"
        case .tw: return "Taiwan (TW)"
        case .jp: return "Japan (JP)"
        case .sg: return "Singapore (SG)"
        case .us: return "United States (US)"
        case .th: return "Thailand (TH)"
        case .my: return "Malaysia (MY)"
        case .none: return "Global Proxy (No Country Direct)"
        }
    }

    var shortLabel: String {
        switch self {
        case .cn: return "CN Direct"
        case .hk: return "HK Direct"
        case .tw: return "TW Direct"
        case .jp: return "JP Direct"
        case .sg: return "SG Direct"
        case .us: return "US Direct"
        case .th: return "TH Direct"
        case .my: return "MY Direct"
        case .none: return "Global"
        }
    }

    var subtitle: String {
        switch self {
        case .cn: return "GEOIP,cn + .cn direct via domestic DoH"
        case .none: return "Skip country GeoIP direct; route non-LAN via PROXY"
        default: return "GEOIP,\(rawValue) + .\(rawValue) direct using geoip.metadb"
        }
    }

    var tldSuffix: String? {
        self == .none ? nil : rawValue
    }
}

struct BuiltinRuleSwitches: Codable, Equatable {
    var countryMode: CountryDirectMode = .cn
    var tailnetSplit: Bool = true
    var lanDirect: Bool = true
    var appleDirect: Bool = true
    var cnAppsDirect: Bool = true
    var overseasFastProxy: Bool = true
    var blockInvalidDomains: Bool = true
    var antiDNSLeak: Bool = true
}

struct EditableVLESSNode: Identifiable, Equatable {
    var id: String { originalName ?? name }
    var originalName: String?
    var name: String = ""
    var server: String = ""
    var port: Int = 443
    var uuid: String = ""
    var network: String = "tcp"
    var security: String = "reality"
    var serverName: String = "swdist.apple.com"
    var fingerprint: String = "chrome"
    var publicKey: String = ""
    var shortID: String = ""
    var flow: String = "xtls-rprx-vision"
    var supportMLKEM768: Bool = true
    var wsPath: String = "/"
    var wsHost: String = ""
    var grpcServiceName: String = ""

    static func fromParsed(_ parsed: ParsedVLESSNode) -> EditableVLESSNode {
        EditableVLESSNode(
            originalName: nil,
            name: parsed.name,
            server: parsed.server,
            port: parsed.port,
            uuid: parsed.uuid,
            network: parsed.network,
            security: parsed.security.isEmpty ? "reality" : parsed.security,
            serverName: parsed.serverName,
            fingerprint: parsed.fingerprint.isEmpty ? "chrome" : parsed.fingerprint,
            publicKey: parsed.publicKey,
            shortID: parsed.shortID,
            flow: parsed.flow,
            supportMLKEM768: true,
            wsPath: parsed.wsPath,
            wsHost: parsed.wsHost,
            grpcServiceName: parsed.grpcServiceName
        )
    }
}

struct EditableTailscaleNode: Equatable {
    var name: String = "TAILSCALE"
    var hostname: String = "pm6-meho"
    var controlURL: String = ""
    var authKey: String = ""
    var baseDomain: String = "example.com"
    var exitNode: String = ""
    var acceptRoutes: Bool = true
    var stateDir: String = "tailscale/default"
}
