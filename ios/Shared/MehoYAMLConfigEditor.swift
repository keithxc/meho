import Foundation

/// Surgical YAML helper that reads and updates nodes, Tailscale settings,
/// built-in rule switches, and Country GeoIP direct rules while preserving
/// existing custom sections (hosts, sniffer, tun, extra DNS entries).
enum MehoYAMLConfigEditor {
    static func parseNodes(from yaml: String) -> (vless: [EditableVLESSNode], tailscale: EditableTailscaleNode?) {
        let blocks = extractListItems(inSection: "proxies", from: yaml)
        var vlessNodes: [EditableVLESSNode] = []
        var tsNode: EditableTailscaleNode?

        let detectedBaseDomain = detectMagicDNSBaseDomain(from: yaml) ?? "example.com"

        for block in blocks {
            let flat = parseFlatKV(block)
            let type = (flat["type"] ?? "").lowercased()
            if type == "vless" {
                let isReality = block.contains("reality-opts:")
                let isTLS = (flat["tls"] ?? "").lowercased() == "true"
                let security = isReality ? "reality" : (isTLS ? "tls" : "none")
                let node = EditableVLESSNode(
                    originalName: flat["name"],
                    name: flat["name"] ?? "VLESS",
                    server: flat["server"] ?? "",
                    port: Int(flat["port"] ?? "443") ?? 443,
                    uuid: flat["uuid"] ?? "",
                    network: flat["network"] ?? "tcp",
                    security: security,
                    serverName: flat["servername"] ?? "",
                    fingerprint: flat["client-fingerprint"] ?? "chrome",
                    publicKey: flat["public-key"] ?? "",
                    shortID: flat["short-id"] ?? "",
                    flow: flat["flow"] ?? "",
                    supportMLKEM768: (flat["support-x25519mlkem768"] ?? "true").lowercased() != "false",
                    wsPath: flat["path"] ?? "/",
                    wsHost: flat["Host"] ?? "",
                    grpcServiceName: flat["grpc-service-name"] ?? ""
                )
                vlessNodes.append(node)
            } else if type == "tailscale" {
                tsNode = EditableTailscaleNode(
                    name: flat["name"] ?? "TAILSCALE",
                    hostname: flat["hostname"] ?? "pm6-meho",
                    controlURL: flat["control-url"] ?? "",
                    authKey: flat["auth-key"] ?? "",
                    baseDomain: detectedBaseDomain,
                    exitNode: flat["exit-node"] ?? "",
                    acceptRoutes: (flat["accept-routes"] ?? "true").lowercased() != "false",
                    stateDir: flat["state-dir"] ?? "tailscale/default"
                )
            }
        }
        return (vlessNodes, tsNode)
    }

    static func detectSwitches(from yaml: String) -> BuiltinRuleSwitches {
        let rules = extractRules(from: yaml)
        let upperSet = Set(rules.map { $0.uppercased() })
        var s = BuiltinRuleSwitches()

        s.countryMode = .none
        for mode in CountryDirectMode.allCases where mode != .none {
            let prefix = "GEOIP,\(mode.rawValue.uppercased()),DIRECT"
            if upperSet.contains(where: { $0.hasPrefix(prefix) }) {
                s.countryMode = mode
                break
            }
        }
        s.tailnetSplit = upperSet.contains(where: { $0.contains("100.64.0.0/10,TAILNET") || $0.contains("100.64.0.0/10,TAILSCALE") })
        s.lanDirect = upperSet.contains(where: { $0.hasPrefix("IP-CIDR,192.168.0.0/16,DIRECT") })
        s.appleDirect = upperSet.contains("GEOSITE,APPLE,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,APPLE.COM,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,ICLOUD.COM,DIRECT")
        s.cnAppsDirect = upperSet.contains("GEOSITE,CN,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,WECHAT.COM,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,XIAOHONGSHU.COM,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,TAOBAO.COM,DIRECT")
            || upperSet.contains("DOMAIN-SUFFIX,BILIBILI.COM,DIRECT")
        s.overseasFastProxy = upperSet.contains("GEOSITE,GFW,PROXY")
            || upperSet.contains("DOMAIN-SUFFIX,GOOGLE.COM,PROXY")
            || upperSet.contains("DOMAIN-SUFFIX,GITHUB.COM,PROXY")
        s.blockInvalidDomains = upperSet.contains("DOMAIN-SUFFIX,INVALID,REJECT") || upperSet.contains("DOMAIN-REGEX,^[^.]+$,REJECT")
        s.antiDNSLeak = yaml.contains("#PROXY")
        return s
    }

    static func upsertVLESS(_ node: EditableVLESSNode, in yaml: String) -> String {
        let rendered = formatVLESSBlock(node)
        let targetName = node.originalName ?? node.name
        var items = extractListItems(inSection: "proxies", from: yaml)
        var replaced = false
        for i in items.indices {
            let kv = parseFlatKV(items[i])
            if kv["name"] == targetName {
                items[i] = rendered
                replaced = true
                break
            }
        }
        if !replaced {
            // Insert VLESS nodes ahead of TAILSCALE so PROXY fallback ordering stays natural.
            if let tsIdx = items.firstIndex(where: { (parseFlatKV($0)["type"] ?? "").lowercased() == "tailscale" }) {
                items.insert(rendered, at: tsIdx)
            } else {
                items.append(rendered)
            }
        }

        var updated = replaceSection("proxies", with: renderListSection("proxies", items: items), in: yaml)
        updated = syncProxyGroups(in: updated)
        updated = ensureDirectBypassForServer(node.server, in: updated)
        return updated
    }

    static func deleteProxy(named name: String, in yaml: String) -> String {
        let items = extractListItems(inSection: "proxies", from: yaml)
            .filter { parseFlatKV($0)["name"] != name }
        var updated = replaceSection("proxies", with: renderListSection("proxies", items: items), in: yaml)
        updated = syncProxyGroups(in: updated)
        return updated
    }

    static func upsertTailscale(_ node: EditableTailscaleNode, in yaml: String) -> String {
        let rendered = formatTailscaleBlock(node)
        var items = extractListItems(inSection: "proxies", from: yaml)
        if let idx = items.firstIndex(where: { (parseFlatKV($0)["type"] ?? "").lowercased() == "tailscale" }) {
            items[idx] = rendered
        } else {
            items.append(rendered)
        }
        var updated = replaceSection("proxies", with: renderListSection("proxies", items: items), in: yaml)
        updated = syncProxyGroups(in: updated)
        if let host = URL(string: node.controlURL)?.host, !host.isEmpty {
            updated = ensureDirectBypassForServer(host, in: updated)
        }
        updated = updateMagicDNSPolicy(baseDomain: node.baseDomain, proxyName: node.name, in: updated)
        return updated
    }

    static func applyRuleSwitches(_ switches: BuiltinRuleSwitches, in yaml: String) -> String {
        let currentRules = extractRules(from: yaml)
        let managed = MehoRulePresets.allManagedUpper

        let baseDomain = detectMagicDNSBaseDomain(from: yaml) ?? "example.com"
        let baseSuffixUpper = "DOMAIN-SUFFIX,\(baseDomain.uppercased()),"

        // Preserve user-specific custom rules (e.g., VPS IP/domain DIRECT, Headscale host DIRECT).
        var preserved: [String] = []
        for rule in currentRules {
            let up = rule.uppercased()
            if managed.contains(up) { continue }
            if up == "MATCH,PROXY" || up == "MATCH,DIRECT" { continue }
            if up.hasPrefix("GEOIP,") && up.hasSuffix(",DIRECT") { continue }
            if up.hasPrefix("IP-CIDR,100.64.0.0/10,") { continue }
            if up.hasPrefix("IP-CIDR6,FD7A:115C:A1E0::/48,") { continue }
            if up.hasPrefix("DOMAIN-SUFFIX,TS.NET,") { continue }
            if up.hasPrefix(baseSuffixUpper) { continue }
            // Drop previous single country TLD direct rules generated by switcher.
            if CountryDirectMode.allCases.compactMap(\.tldSuffix).contains(where: { up == "DOMAIN-SUFFIX,\($0.uppercased()),DIRECT" }) {
                continue
            }
            preserved.append(rule)
        }

        var next: [String] = []
        func appendUnique(_ list: [String]) {
            for item in list where !next.contains(where: { $0.caseInsensitiveCompare(item) == .orderedSame }) {
                next.append(item)
            }
        }

        if switches.tailnetSplit {
            appendUnique([
                "IP-CIDR,100.64.0.0/10,TAILNET,no-resolve",
                "IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve",
                "DOMAIN-SUFFIX,\(baseDomain),TAILNET",
                "DOMAIN-SUFFIX,ts.net,TAILNET",
            ])
        }
        if switches.lanDirect {
            appendUnique(MehoRulePresets.lanDirectRules)
        }
        if switches.blockInvalidDomains {
            appendUnique(MehoRulePresets.invalidBlockRules)
        }

        // Keep VPS/user-specific rules ahead of broad domain/GeoIP matchers.
        appendUnique(preserved)

        if switches.lanDirect {
            appendUnique(MehoRulePresets.ntpDirectRules)
        }
        if switches.cnAppsDirect {
            appendUnique(MehoRulePresets.cnAppsDirectRules)
        }
        if switches.appleDirect {
            appendUnique(MehoRulePresets.appleDirectRules)
        }
        if switches.overseasFastProxy {
            appendUnique(MehoRulePresets.overseasProxyRules)
            if switches.countryMode == .cn {
                appendUnique(MehoRulePresets.cnNonCNGeoProxyRules)
            }
        }
        if let tld = switches.countryMode.tldSuffix {
            appendUnique([
                "DOMAIN-SUFFIX,\(tld),DIRECT",
                "GEOIP,\(tld),DIRECT",
            ])
        }
        appendUnique(["MATCH,PROXY"])

        var updated = replaceSection("rules", with: renderRulesSection(next), in: yaml)
        updated = updateAntiDNSLeak(enabled: switches.antiDNSLeak, in: updated)
        updated = updateCountryDNSPolicy(countryMode: switches.countryMode, in: updated)
        return updated
    }

    // MARK: - Formatting & Section Surgery

    private static func syncProxyGroups(in yaml: String) -> String {
        let parsed = parseNodes(from: yaml)
        let vlessNames = parsed.vless.map(\.name)
        let tsName = parsed.tailscale?.name

        var groups = extractListItems(inSection: "proxy-groups", from: yaml)
        var otherGroups: [String] = []
        for g in groups {
            let name = parseFlatKV(g)["name"] ?? ""
            if name != "PROXY" && name != "TAILNET" {
                otherGroups.append(g)
            }
        }

        var newGroups: [String] = []
        if vlessNames.count > 1 {
            var lines = [
                "- name: PROXY",
                "  type: fallback",
                "  proxies:",
            ]
            for n in vlessNames { lines.append("  - \(quoted(n))") }
            lines += [
                "  url: https://www.gstatic.com/generate_204",
                "  interval: 60",
                "  timeout: 5000",
                "  max-failed-times: 2",
            ]
            newGroups.append(lines.joined(separator: "\n"))
        } else {
            var lines = [
                "- name: PROXY",
                "  type: select",
                "  proxies:",
            ]
            for n in vlessNames { lines.append("  - \(quoted(n))") }
            lines.append("  - DIRECT")
            newGroups.append(lines.joined(separator: "\n"))
        }

        if let tsName {
            newGroups.append([
                "- name: TAILNET",
                "  type: select",
                "  proxies:",
                "  - \(quoted(tsName))",
                "  - DIRECT",
            ].joined(separator: "\n"))
        }
        newGroups.append(contentsOf: otherGroups)
        return replaceSection("proxy-groups", with: renderListSection("proxy-groups", items: newGroups), in: yaml)
    }

    private static func formatVLESSBlock(_ node: EditableVLESSNode) -> String {
        var lines: [String] = [
            "- name: \(quoted(node.name))",
            "  type: vless",
            "  server: \(quoted(node.server))",
            "  port: \(node.port)",
            "  uuid: \(quoted(node.uuid))",
            "  network: \(node.network)",
            "  udp: true",
        ]
        if node.security == "reality" {
            let sni = node.serverName.isEmpty ? node.server : node.serverName
            lines += [
                "  tls: true",
                "  servername: \(quoted(sni))",
                "  client-fingerprint: \(quoted(node.fingerprint))",
                "  reality-opts:",
                "    public-key: \(quoted(node.publicKey))",
                "    short-id: \(quoted(node.shortID))",
                "    support-x25519mlkem768: \(node.supportMLKEM768 ? "true" : "false")",
                "  spider-x: \"/\"",
            ]
            if !node.flow.isEmpty {
                lines.append("  flow: \(quoted(node.flow))")
            }
        } else if node.security == "tls" {
            lines.append("  tls: true")
            if !node.serverName.isEmpty { lines.append("  servername: \(quoted(node.serverName))") }
            if !node.fingerprint.isEmpty { lines.append("  client-fingerprint: \(quoted(node.fingerprint))") }
        }
        if node.network == "ws" {
            lines += [
                "  ws-opts:",
                "    path: \(quoted(node.wsPath))",
                "    headers:",
                "      Host: \(quoted(node.wsHost.isEmpty ? node.server : node.wsHost))",
            ]
        } else if node.network == "grpc", !node.grpcServiceName.isEmpty {
            lines += [
                "  grpc-opts:",
                "    grpc-service-name: \(quoted(node.grpcServiceName))",
            ]
        }
        return lines.joined(separator: "\n")
    }

    private static func formatTailscaleBlock(_ node: EditableTailscaleNode) -> String {
        var lines: [String] = [
            "- name: \(quoted(node.name))",
            "  type: tailscale",
            "  hostname: \(quoted(node.hostname.isEmpty ? "pm6-meho" : node.hostname))",
            "  state-dir: \(quoted(node.stateDir.isEmpty ? "tailscale/default" : node.stateDir))",
            "  accept-routes: \(node.acceptRoutes ? "true" : "false")",
            "  udp: true",
        ]
        let ctrl = node.controlURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ctrl.isEmpty { lines.append("  control-url: \(quoted(ctrl))") }
        let key = node.authKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { lines.append("  auth-key: \(quoted(key))") }
        let exit = node.exitNode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !exit.isEmpty { lines.append("  exit-node: \(quoted(exit))") }
        return lines.joined(separator: "\n")
    }

    private static func ensureDirectBypassForServer(_ host: String, in yaml: String) -> String {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return yaml }
        let rule: String
        if trimmed.contains(":") {
            rule = "IP-CIDR6,\(trimmed)/128,DIRECT,no-resolve"
        } else if trimmed.split(separator: ".").count == 4,
                  trimmed.split(separator: ".").allSatisfy({ Int($0) != nil }) {
            rule = "IP-CIDR,\(trimmed)/32,DIRECT,no-resolve"
        } else {
            rule = "DOMAIN,\(trimmed),DIRECT"
        }
        var rules = extractRules(from: yaml)
        if rules.contains(where: { $0.caseInsensitiveCompare(rule) == .orderedSame }) {
            return yaml
        }
        let insertIdx = rules.firstIndex(where: { $0.uppercased().hasPrefix("GEOIP,") || $0.uppercased().hasPrefix("MATCH,") }) ?? rules.count
        rules.insert(rule, at: insertIdx)
        return replaceSection("rules", with: renderRulesSection(rules), in: yaml)
    }

    private static func updateMagicDNSPolicy(baseDomain: String, proxyName: String, in yaml: String) -> String {
        let clean = baseDomain.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !clean.isEmpty else { return yaml }
        let targetKey = "+.\(clean)"
        let lines = yaml.components(separatedBy: "\n")
        var out: [String] = []
        var found = false
        for line in lines {
            if line.contains("tailscale://") && !line.contains("ts.net") {
                out.append("    \"\(targetKey)\": \"tailscale://\(proxyName)\"")
                found = true
            } else {
                out.append(line)
            }
        }
        return found ? out.joined(separator: "\n") : yaml
    }

    private static func updateAntiDNSLeak(enabled: Bool, in yaml: String) -> String {
        var result = yaml
        if enabled {
            result = result.replacingOccurrences(of: "- https://1.1.1.1/dns-query\n", with: "- https://1.1.1.1/dns-query#PROXY\n")
            result = result.replacingOccurrences(of: "- https://8.8.8.8/dns-query\n", with: "- https://8.8.8.8/dns-query#PROXY\n")
        } else {
            result = result.replacingOccurrences(of: "https://1.1.1.1/dns-query#PROXY", with: "https://1.1.1.1/dns-query")
            result = result.replacingOccurrences(of: "https://8.8.8.8/dns-query#PROXY", with: "https://8.8.8.8/dns-query")
        }
        return result
    }

    private static func updateCountryDNSPolicy(countryMode: CountryDirectMode, in yaml: String) -> String {
        var lines = yaml.components(separatedBy: "\n")
        guard let policyIdx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "nameserver-policy:" }) else {
            return yaml
        }
        let policyIndent = lines[policyIdx].prefix(while: { $0 == " " }).count
        var endIdx = policyIdx + 1
        while endIdx < lines.count {
            let line = lines[endIdx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                break
            }
            let indent = line.prefix(while: { $0 == " " }).count
            if indent <= policyIndent && !trimmed.hasPrefix("#") {
                break
            }
            endIdx += 1
        }

        var kept: [String] = []
        var skippingBlock = false
        var skippedIndent = 0
        for i in (policyIdx + 1)..<endIdx {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count
            if skippingBlock {
                if indent > skippedIndent || trimmed.hasPrefix("- ") {
                    continue
                }
                skippingBlock = false
            }
            let low = trimmed.lowercased()
            if low.hasPrefix("\"geosite:cn") || low.hasPrefix("'geosite:cn") || low.hasPrefix("geosite:cn")
                || low.hasPrefix("\"+.cn\":") || low.hasPrefix("'+.cn':") || low.hasPrefix("+.cn:") {
                skippingBlock = true
                skippedIndent = indent
                continue
            }
            kept.append(line)
        }

        if countryMode == .cn {
            let entryIndent = String(repeating: " ", count: policyIndent + 2)
            let itemIndent = String(repeating: " ", count: policyIndent + 4)
            kept.append("\(entryIndent)\"geosite:cn,private\":")
            kept.append("\(itemIndent)- https://dns.alidns.com/dns-query")
            kept.append("\(itemIndent)- https://doh.pub/dns-query")
        }

        lines.replaceSubrange((policyIdx + 1)..<endIdx, with: kept)
        return lines.joined(separator: "\n")
    }

    private static func detectMagicDNSBaseDomain(from yaml: String) -> String? {
        for raw in yaml.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.contains("tailscale://"), let colon = line.firstIndex(of: ":") {
                let rawKey = String(line[..<colon])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
                if rawKey.hasPrefix("+.") && rawKey != "+.ts.net" {
                    return String(rawKey.dropFirst(2))
                }
            }
        }
        return nil
    }

    private static func extractRules(from yaml: String) -> [String] {
        guard let body = sectionRange("rules", in: yaml) else { return [] }
        return body.lines.compactMap { raw in
            let t = raw.trimmingCharacters(in: .whitespaces)
            guard t.hasPrefix("- ") else { return nil }
            return String(t.dropFirst(2)).trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        }
    }

    private static func renderRulesSection(_ rules: [String]) -> String {
        var out = ["rules:"]
        for r in rules { out.append("- \(r)") }
        return out.joined(separator: "\n")
    }

    private static func renderListSection(_ name: String, items: [String]) -> String {
        var out = ["\(name):"]
        for item in items {
            out.append(item)
        }
        return out.joined(separator: "\n")
    }

    private static func extractListItems(inSection section: String, from yaml: String) -> [String] {
        guard let range = sectionRange(section, in: yaml) else { return [] }
        var items: [String] = []
        var current: [String] = []
        var itemIndent: Int?
        for line in range.lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let indent = line.prefix(while: { $0 == " " }).count
            if trimmed.hasPrefix("- ") && (itemIndent == nil || indent == itemIndent) {
                itemIndent = indent
                if !current.isEmpty {
                    items.append(normalizeItemIndent(current))
                }
                current = [line]
            } else if !current.isEmpty {
                current.append(line)
            }
        }
        if !current.isEmpty {
            items.append(normalizeItemIndent(current))
        }
        return items
    }

    private static func normalizeItemIndent(_ lines: [String]) -> String {
        let baseIndent = lines.first?.prefix(while: { $0 == " " }).count ?? 0
        return lines.map { line in
            let drop = min(baseIndent, line.prefix(while: { $0 == " " }).count)
            return String(line.dropFirst(drop))
        }.joined(separator: "\n")
    }

    private static func parseFlatKV(_ block: String) -> [String: String] {
        var out: [String: String] = [:]
        for raw in block.components(separatedBy: "\n") {
            var t = raw.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("- ") { t = String(t.dropFirst(2)).trimmingCharacters(in: .whitespaces) }
            guard let idx = t.firstIndex(of: ":") else { continue }
            let key = String(t[..<idx]).trimmingCharacters(in: .whitespaces)
            let val = String(t[t.index(after: idx)...]).trimmingCharacters(in: .whitespaces)
            if !val.isEmpty {
                out[key] = val.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return out
    }

    private struct SectionSlice {
        let startLine: Int
        let endLine: Int
        let lines: [String]
    }

    private static func sectionRange(_ name: String, in yaml: String) -> SectionSlice? {
        let lines = yaml.components(separatedBy: "\n")
        guard let start = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "\(name):" && !$0.hasPrefix(" ") }) else {
            return nil
        }
        var end = start + 1
        while end < lines.count {
            let line = lines[end]
            if !line.isEmpty && !line.hasPrefix(" ") && !line.hasPrefix("-") && !line.hasPrefix("#") {
                break
            }
            end += 1
        }
        return SectionSlice(startLine: start, endLine: end, lines: Array(lines[(start + 1)..<end]))
    }

    private static func replaceSection(_ name: String, with replacement: String, in yaml: String) -> String {
        var lines = yaml.components(separatedBy: "\n")
        if let slice = sectionRange(name, in: yaml) {
            lines.replaceSubrange(slice.startLine..<slice.endLine, with: replacement.components(separatedBy: "\n"))
            return lines.joined(separator: "\n")
        }
        return yaml + (yaml.hasSuffix("\n") ? "" : "\n") + replacement + "\n"
    }

    private static func quoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
