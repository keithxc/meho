import Combine
import Foundation

/// Presentation-only privacy masking modeled on Nib's NibPrivacyStore.
/// Masked by default on launch and re-masked automatically when leaving the app
/// so IPs, domains, ports, URLs, UUIDs, and keys never leak on screen or in screenshots.
@MainActor
final class MehoPrivacyStore: ObservableObject {
    static let maskByDefaultKey = "meho.privacy.maskByDefault.v1"

    @Published private(set) var maskByDefault: Bool
    @Published private(set) var isRevealed: Bool = false

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults.object(forKey: Self.maskByDefaultKey) != nil {
            self.maskByDefault = defaults.bool(forKey: Self.maskByDefaultKey)
        } else {
            self.maskByDefault = true
        }
    }

    var isMasked: Bool {
        maskByDefault && !isRevealed
    }

    func toggleReveal() {
        guard maskByDefault else {
            isRevealed = false
            return
        }
        isRevealed.toggle()
    }

    func reveal() {
        if maskByDefault && !isRevealed {
            isRevealed = true
        }
    }

    func hide() {
        if isRevealed {
            isRevealed = false
        }
    }

    func setMaskByDefault(_ enabled: Bool) {
        maskByDefault = enabled
        isRevealed = false
        defaults.set(enabled, forKey: Self.maskByDefaultKey)
    }

    // MARK: - Formatting Helpers

    func endpoint(server: String, port: Int) -> String {
        isMasked ? MehoRedactor.maskEndpoint(server: server, port: port) : "\(server):\(port)"
    }

    func host(_ server: String) -> String {
        isMasked ? MehoRedactor.maskHost(server) : server
    }

    func port(_ port: Int) -> String {
        isMasked ? MehoRedactor.maskPort(port) : "\(port)"
    }

    func domain(_ domain: String) -> String {
        isMasked ? MehoRedactor.maskDomain(domain) : domain
    }

    func url(_ raw: String) -> String {
        isMasked ? MehoRedactor.maskURL(raw) : raw
    }

    func secret(_ value: String) -> String {
        isMasked ? MehoRedactor.maskSecret(value) : value
    }

    func text(_ raw: String) -> String {
        isMasked ? MehoRedactor.redactText(raw) : raw
    }

    func yaml(_ raw: String) -> String {
        isMasked ? MehoRedactor.redactYAML(raw) : raw
    }
}

/// Deterministic redactor for IPs, domains, ports, URLs, UUIDs, and credential strings.
enum MehoRedactor {
    static let secretMask = "••••••••"
    static let portMask = "****"
    static let ipv4Mask = "***.***.***.***"
    static let ipv6Mask = "****:****::****"
    static let bracketedIPv6Mask = "[****::****]"

    private static let nonDomainExtensions: Set<String> = [
        "yaml", "yml", "metadb", "dat", "state", "log", "json", "txt", "swift", "go", "md", "plist", "mmdb"
    ]

    private static let sensitiveYAMLKeys: Set<String> = [
        "server", "port", "uuid", "public-key", "short-id", "servername", "sni",
        "control-url", "auth-key", "password", "secret", "base-domain",
        "exit-node", "private-key", "pre-shared-key",
        "mixed-port", "socks-port", "redir-port", "tproxy-port", "external-controller"
    ]

    private static let secretOnlyYAMLKeys: Set<String> = [
        "uuid", "public-key", "short-id", "auth-key", "password", "secret", "private-key", "pre-shared-key"
    ]

    private static let portYAMLKeys: Set<String> = [
        "port", "mixed-port", "socks-port", "redir-port", "tproxy-port"
    ]

    // Compiled regexes (all valid constant literals)
    private static let urlRegex = try! NSRegularExpression(
        pattern: #"\b(?:https?|vless|vmess|trojan|ss|ssr|hysteria2?|tuic|wss?|tls|quic|socks5?)://[^\s\)\]\}\"'<>]+"#,
        options: [.caseInsensitive]
    )

    private static let bracketedIPv6Regex = try! NSRegularExpression(
        pattern: #"\[([0-9a-fA-F:]{2,45})\](?::(\d{1,5}))?"#
    )

    private static let bareIPv6Regex = try! NSRegularExpression(
        pattern: #"(?<![0-9a-fA-F:])(?:(?:[0-9a-fA-F]{1,4}:){3,8}[0-9a-fA-F]{1,4}|(?:[0-9a-fA-F]{1,4}:){1,6}:[0-9a-fA-F]{0,4}(?::[0-9a-fA-F]{1,4}){0,5}|::(?:[0-9a-fA-F]{1,4}:){0,5}[0-9a-fA-F]{1,4})(?:/\d{1,3})?(?![0-9a-fA-F:])"#
    )

    private static let ipv4Regex = try! NSRegularExpression(
        pattern: #"(?<![0-9.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?::(\d{1,5})|/(\d{1,2}))?(?![0-9.])"#
    )

    private static let uuidRegex = try! NSRegularExpression(
        pattern: #"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b"#
    )

    private static let tsKeyRegex = try! NSRegularExpression(
        pattern: #"\b(?:tskey-[A-Za-z0-9_-]{4,}|(nodekey|mkey|discokey|privkey):[0-9a-fA-F]{6,})\b"#
    )

    private static let domainRegex = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9_@/\-])((?:[+*]\.)?(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+([a-zA-Z]{2,24}))(?::(\d{1,5}))?(?![A-Za-z0-9_/\-])"#
    )

    private static let kvPortRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(port|listen|socks-port|mixed-port|redir-port|tproxy-port)(\s*[:=]\s*)([0-9]{1,5}|:[0-9]{1,5})\b"#
    )

    private static let yamlKeyLineRegex = try! NSRegularExpression(
        pattern: #"^(\s*(?:-\s+)?)([A-Za-z0-9_-]+)(\s*:\s*)(.+?)\s*$"#
    )

    private static let yamlFlowKVRegex = try! NSRegularExpression(
        pattern: #"(?i)\b(public-key|short-id|auth-key|password|secret|private-key|pre-shared-key|servername|sni|server|base-domain|control-url|exit-node)(\s*:\s*)(\"[^\"]*\"|'[^']*'|[^,\}\]\s]+)"#
    )

    static func isIPv4(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { seg in
            guard let n = Int(seg), n >= 0, n <= 255 else { return false }
            return true
        }
    }

    static func isIPv6(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        let colons = trimmed.filter { $0 == ":" }.count
        guard colons >= 2 else { return false }
        return trimmed.allSatisfy { ch in
            ch.isHexDigit || ch == ":" || ch == "."
        }
    }

    static func maskHost(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if isIPv4(trimmed) { return ipv4Mask }
        if isIPv6(trimmed) { return bracketedIPv6Mask }
        return maskDomain(trimmed)
    }

    static func maskPort(_ port: Int) -> String {
        port > 0 ? portMask : "—"
    }

    static func maskEndpoint(server: String, port: Int) -> String {
        let maskedHost = maskHost(server)
        if maskedHost.isEmpty { return portMask }
        return "\(maskedHost):\(portMask)"
    }

    static func maskDomain(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var prefix = ""
        var body = trimmed
        if body.hasPrefix("*.") || body.hasPrefix("+.") {
            prefix = String(body.prefix(2))
            body = String(body.dropFirst(2))
        }
        let labels = body.split(separator: ".")
        if labels.count >= 3 {
            return "\(prefix)***.****.***"
        } else if labels.count == 2 {
            return "\(prefix)***.***"
        }
        return "\(prefix)****"
    }

    static func maskSecret(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : secretMask
    }

    static func maskURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        guard let schemeRange = trimmed.range(of: "://") else {
            return maskHost(trimmed)
        }
        let scheme = String(trimmed[..<schemeRange.lowerBound])
        let afterScheme = String(trimmed[schemeRange.upperBound...])

        let splitIndex = afterScheme.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" })
        let authority = splitIndex.map { String(afterScheme[..<$0]) } ?? afterScheme
        let suffix = splitIndex.map { String(afterScheme[$0...]) } ?? ""

        let hasUserInfo = authority.contains("@")
        let hostPort = hasUserInfo ? String(authority.split(separator: "@", maxSplits: 1).last ?? "") : authority

        var hostPart = hostPort
        var hasPort = false
        if hostPort.hasPrefix("["), let closeBracket = hostPort.firstIndex(of: "]") {
            hostPart = String(hostPort[...closeBracket])
            let afterBracket = hostPort[hostPort.index(after: closeBracket)...]
            hasPort = afterBracket.hasPrefix(":") && afterBracket.count > 1
        } else if let colon = hostPort.lastIndex(of: ":") {
            let candidatePort = hostPort[hostPort.index(after: colon)...]
            if !candidatePort.isEmpty && candidatePort.allSatisfy(\.isNumber) {
                hostPart = String(hostPort[..<colon])
                hasPort = true
            }
        }

        let maskedHost = maskHost(hostPart)
        let userPrefix = hasUserInfo ? "****@" : ""
        let portSuffix = hasPort ? ":\(portMask)" : ""
        let pathSuffix = (suffix.isEmpty || suffix == "/") ? "" : "/****"
        return "\(scheme)://\(userPrefix)\(maskedHost)\(portSuffix)\(pathSuffix)"
    }

    static func redactText(_ input: String) -> String {
        guard !input.isEmpty else { return input }
        var result = input

        // 1. Full URLs
        result = replaceMatches(in: result, regex: urlRegex) { match, ns in
            maskURL(ns.substring(with: match.range))
        }

        // 2. Bracketed IPv6 + optional port
        result = replaceMatches(in: result, regex: bracketedIPv6Regex) { match, ns in
            let inner = ns.substring(with: match.range(at: 1))
            guard isIPv6(inner) else { return ns.substring(with: match.range) }
            let hasPort = match.range(at: 2).location != NSNotFound
            return hasPort ? "\(bracketedIPv6Mask):\(portMask)" : bracketedIPv6Mask
        }

        // 3. Bare IPv6 (with optional CIDR)
        result = replaceMatches(in: result, regex: bareIPv6Regex) { match, ns in
            let token = ns.substring(with: match.range)
            if token.contains("/") {
                return "\(ipv6Mask)/**"
            }
            let colonCount = token.filter { $0 == ":" }.count
            if colonCount >= 8 && !token.contains("::") {
                return "\(ipv6Mask):\(portMask)"
            }
            return ipv6Mask
        }

        // 4. IPv4 (+ optional :port or /cidr)
        result = replaceMatches(in: result, regex: ipv4Regex) { match, ns in
            if match.range(at: 1).location != NSNotFound {
                return "\(ipv4Mask):\(portMask)"
            }
            if match.range(at: 2).location != NSNotFound {
                return "\(ipv4Mask)/**"
            }
            return ipv4Mask
        }

        // 5. UUIDs
        result = replaceMatches(in: result, regex: uuidRegex) { _, _ in
            "••••••••-••••"
        }

        // 6. Tailscale / Headscale keys
        result = replaceMatches(in: result, regex: tsKeyRegex) { match, ns in
            if match.range(at: 1).location != NSNotFound {
                let prefix = ns.substring(with: match.range(at: 1))
                return "\(prefix):••••"
            }
            return "tskey-••••"
        }

        // 7. Domains (+ optional :port)
        result = replaceMatches(in: result, regex: domainRegex) { match, ns in
            let domainToken = ns.substring(with: match.range(at: 1))
            let tld = ns.substring(with: match.range(at: 2)).lowercased()
            guard !nonDomainExtensions.contains(tld) else {
                return ns.substring(with: match.range)
            }
            let masked = maskDomain(domainToken)
            let hasPort = match.range(at: 3).location != NSNotFound
            return hasPort ? "\(masked):\(portMask)" : masked
        }

        // 8. Standalone port key-values
        result = replaceMatches(in: result, regex: kvPortRegex) { match, ns in
            let key = ns.substring(with: match.range(at: 1))
            let sep = ns.substring(with: match.range(at: 2))
            return "\(key)\(sep)\(portMask)"
        }

        return result
    }

    static func redactYAML(_ yaml: String) -> String {
        guard !yaml.isEmpty else { return yaml }
        let lines = yaml.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.map { rawLine -> String in
            let line = String(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                return redactText(line)
            }
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            if let match = yamlKeyLineRegex.firstMatch(in: line, range: range) {
                let prefix = ns.substring(with: match.range(at: 1))
                let key = ns.substring(with: match.range(at: 2))
                let sep = ns.substring(with: match.range(at: 3))
                let value = ns.substring(with: match.range(at: 4))
                let keyLower = key.lowercased()
                if sensitiveYAMLKeys.contains(keyLower), !value.isEmpty {
                    let cleanVal = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                    if cleanVal.isEmpty {
                        return "\(prefix)\(key)\(sep)\(value)"
                    }
                    if portYAMLKeys.contains(keyLower) {
                        return "\(prefix)\(key)\(sep)\(portMask)"
                    }
                    if secretOnlyYAMLKeys.contains(keyLower) {
                        return "\(prefix)\(key)\(sep)\"\(secretMask)\""
                    }
                    if keyLower == "control-url" {
                        return "\(prefix)\(key)\(sep)\"\(maskURL(cleanVal))\""
                    }
                    if keyLower == "server" || keyLower == "servername" || keyLower == "sni" || keyLower == "base-domain" || keyLower == "exit-node" {
                        return "\(prefix)\(key)\(sep)\"\(maskHost(cleanVal))\""
                    }
                    return "\(prefix)\(key)\(sep)\"\(redactText(cleanVal))\""
                }
            }
            let flowRedacted = replaceMatches(in: line, regex: yamlFlowKVRegex) { match, ns in
                let key = ns.substring(with: match.range(at: 1))
                let sep = ns.substring(with: match.range(at: 2))
                let rawVal = ns.substring(with: match.range(at: 3))
                let cleanVal = rawVal.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                let keyLower = key.lowercased()
                if secretOnlyYAMLKeys.contains(keyLower) {
                    return "\(key)\(sep)\"\(secretMask)\""
                }
                if keyLower == "control-url" {
                    return "\(key)\(sep)\"\(maskURL(cleanVal))\""
                }
                return "\(key)\(sep)\"\(maskHost(cleanVal))\""
            }
            return redactText(flowRedacted)
        }.joined(separator: "\n")
    }

    private static func replaceMatches(
        in input: String,
        regex: NSRegularExpression,
        replacement: (NSTextCheckingResult, NSString) -> String
    ) -> String {
        let ns = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return input }
        let mutable = NSMutableString(string: input)
        for match in matches.reversed() {
            let sub = replacement(match, ns)
            mutable.replaceCharacters(in: match.range, with: sub)
        }
        return mutable as String
    }
}
