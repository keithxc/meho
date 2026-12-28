import Foundation

struct ParsedVLESSNode: Equatable {
    let name: String
    let server: String
    let port: Int
    let uuid: String
    let network: String
    let security: String
    let serverName: String
    let fingerprint: String
    let publicKey: String
    let shortID: String
    let flow: String
    let wsPath: String
    let wsHost: String
    let grpcServiceName: String
    let alpn: [String]
}

enum QuickConfigError: LocalizedError {
    case invalidVLESSURI(String)
    case invalidControlURL(String)

    var errorDescription: String? {
        switch self {
        case .invalidVLESSURI(let reason): return "Invalid VLESS URI: \(reason)"
        case .invalidControlURL(let reason): return "Invalid Headscale URL: \(reason)"
        }
    }
}

enum MehoQuickConfig {
    static func parseVLESS(_ rawURI: String) throws -> ParsedVLESSNode {
        let trimmed = rawURI.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("vless://"),
              let components = URLComponents(string: trimmed) else {
            throw QuickConfigError.invalidVLESSURI("Must start with vless://")
        }
        guard let uuid = components.user, !uuid.isEmpty else {
            throw QuickConfigError.invalidVLESSURI("Missing UUID")
        }
        guard let host = components.host, !host.isEmpty else {
            throw QuickConfigError.invalidVLESSURI("Missing server host")
        }
        let port = components.port ?? 443
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name.lowercased()] = item.value ?? ""
        }
        let rawName = components.fragment?.removingPercentEncoding?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (rawName?.isEmpty == false ? rawName! : "VLESS-Edge")
        let alpnRaw = query["alpn"] ?? ""
        let alpn = alpnRaw.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }

        return ParsedVLESSNode(
            name: name,
            server: host,
            port: port,
            uuid: uuid,
            network: (query["type"]?.isEmpty == false ? query["type"]! : "tcp"),
            security: (query["security"] ?? "").lowercased(),
            serverName: query["sni"] ?? "",
            fingerprint: (query["fp"]?.isEmpty == false ? query["fp"]! : "chrome"),
            publicKey: query["pbk"] ?? "",
            shortID: query["sid"] ?? "",
            flow: query["flow"] ?? "",
            wsPath: (query["path"]?.isEmpty == false ? query["path"]! : "/"),
            wsHost: query["host"] ?? "",
            grpcServiceName: query["servicename"] ?? "",
            alpn: alpn
        )
    }

    static func generateYAML(from input: QuickSetupInput) throws -> String {
        let vless = try parseVLESS(input.vlessURI)
        let controlURL = input.headscaleControlURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var headscaleHost: String?
        if input.tailscaleEnabled && !controlURL.isEmpty {
            guard let url = URL(string: controlURL), let host = url.host, !host.isEmpty else {
                throw QuickConfigError.invalidControlURL("Expected https://host:port")
            }
            headscaleHost = host
        }

        let baseDomain = input.tailscaleBaseDomain
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))

        var lines: [String] = [
            "mode: rule",
            "log-level: info",
            "ipv6: true",
            "unified-delay: true",
            "geo-auto-update: false",
            "profile:",
            "  store-selected: true",
            "",
            "dns:",
            "  enable: true",
            "  ipv6: true",
            "  enhanced-mode: fake-ip",
            "  fake-ip-range: 198.18.0.1/16",
            "  fake-ip-filter:",
            "    - \"*.lan\"",
            "    - \"*.local\"",
            "    - \"*.localhost\"",
            "    - \"stun.*.*\"",
            "    - \"stun.*.*.*\"",
            "    - \(yamlQuoted(vless.server))"
        ]

        if let hsHost = headscaleHost, hsHost != vless.server {
            lines.append("    - \(yamlQuoted(hsHost))")
        }
        if input.tailscaleEnabled && !baseDomain.isEmpty {
            lines.append("    - \(yamlQuoted("+.\(baseDomain)"))")
        }
        if input.tailscaleEnabled {
            lines.append("    - \"+.ts.net\"")
        }

        lines += [
            "  default-nameserver:",
            "    - 223.5.5.5",
            "    - 119.29.29.29",
            "    - 2400:3200::1",
            "    - 2402:4e00::",
            "  nameserver:",
            "    - https://1.1.1.1/dns-query#PROXY",
            "    - https://8.8.8.8/dns-query#PROXY",
            "  proxy-server-nameserver:",
            "    - https://dns.alidns.com/dns-query",
            "    - https://doh.pub/dns-query",
            "  direct-nameserver:",
            "    - https://dns.alidns.com/dns-query",
            "    - https://doh.pub/dns-query",
            "  direct-nameserver-follow-policy: false",
            "  nameserver-policy:"
        ]

        if input.tailscaleEnabled {
            if !baseDomain.isEmpty {
                lines.append("    \(yamlQuoted("+.\(baseDomain)")): \"tailscale://TAILSCALE\"")
            }
            lines.append("    \"+.ts.net\": \"tailscale://TAILSCALE\"")
        }
        lines += [
            "    \"geosite:cn,private\":",
            "      - https://dns.alidns.com/dns-query",
            "      - https://doh.pub/dns-query",
            "",
            "sniffer:",
            "  enable: true",
            "  skip-domain:",
            "    - \"+.tailscale.com\"",
            "    - \"+.tailscale.io\"",
            "    - \"+.nip.io\"",
            "  sniff:",
            "    HTTP:",
            "      ports: [80, 8080-8880]",
            "      override-destination: true",
            "    TLS:",
            "      ports: [443, 8443]",
            "    QUIC:",
            "      ports: [443, 8443]",
            "",
            "tun:",
            "  enable: true",
            "  stack: gvisor",
            "  mtu: 1500",
            "  auto-route: false",
            "  auto-detect-interface: false",
            "  inet4-address:",
            "    - 198.18.0.1/16",
            "  inet6-address:",
            "    - fdfe:dcba:9876::1/126",
            "  dns-hijack:",
            "    - any:53",
            "    - tcp://any:53",
            "",
            "proxies:"
        ]

        lines += formatVLESSProxy(vless)
        if input.tailscaleEnabled {
            lines += formatTailscaleProxy(input: input, controlURL: controlURL)
        }

        lines += [
            "",
            "proxy-groups:",
            "  - name: PROXY",
            "    type: select",
            "    proxies:",
            "      - \(yamlQuoted(vless.name))",
            "      - DIRECT"
        ]

        if input.tailscaleEnabled {
            lines += [
                "  - name: TAILNET",
                "    type: select",
                "    proxies:",
                "      - TAILSCALE",
                "      - DIRECT"
            ]
        }

        lines += [
            "",
            "rules:"
        ]

        if input.tailscaleEnabled {
            lines += [
                "  - IP-CIDR,100.64.0.0/10,TAILNET,no-resolve",
                "  - IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve",
                "  - DOMAIN-SUFFIX,ts.net,TAILNET"
            ]
            if !baseDomain.isEmpty {
                lines.append("  - DOMAIN-SUFFIX,\(baseDomain),TAILNET")
            }
            if let hsHost = headscaleHost {
                lines.append("  - DOMAIN,\(hsHost),DIRECT")
            }
        }

        lines += [
            "  - DOMAIN,\(vless.server),DIRECT",
            "  - IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
            "  - IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
            "  - IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
            "  - IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
            "  - IP-CIDR,169.254.0.0/16,DIRECT,no-resolve",
            "  - IP-CIDR6,::1/128,DIRECT,no-resolve",
            "  - IP-CIDR6,fe80::/10,DIRECT,no-resolve",
            "  - DOMAIN-SUFFIX,local,DIRECT",
            "  - DOMAIN-SUFFIX,lan,DIRECT",
            "  - DOMAIN-SUFFIX,cn,DIRECT"
        ]

        if input.useGeoIPCN {
            lines.append("  - GEOIP,CN,DIRECT")
        }
        lines.append("  - MATCH,PROXY")

        return lines.joined(separator: "\n") + "\n"
    }

    static func starterTemplateYAML() -> String {
        """
        mode: rule
        log-level: info
        ipv6: true
        unified-delay: true
        geo-auto-update: false

        dns:
          enable: true
          ipv6: true
          enhanced-mode: fake-ip
          fake-ip-range: 198.18.0.1/16
          fake-ip-filter:
            - "*.lan"
            - "*.local"
            - "stun.*.*"
            - "+.example.com"
            - "+.ts.net"
          default-nameserver:
            - 223.5.5.5
            - 119.29.29.29
          nameserver:
            - https://1.1.1.1/dns-query#PROXY
            - https://8.8.8.8/dns-query#PROXY
          proxy-server-nameserver:
            - https://dns.alidns.com/dns-query
            - https://doh.pub/dns-query
          direct-nameserver:
            - https://dns.alidns.com/dns-query
            - https://doh.pub/dns-query
          nameserver-policy:
            "+.example.com": "tailscale://TAILSCALE"
            "+.ts.net": "tailscale://TAILSCALE"
            "geosite:cn,private":
              - https://dns.alidns.com/dns-query
              - https://doh.pub/dns-query

        tun:
          enable: true
          stack: gvisor
          mtu: 1500
          auto-route: false
          auto-detect-interface: false
          inet4-address:
            - 198.18.0.1/16
          inet6-address:
            - fdfe:dcba:9876::1/126
          dns-hijack:
            - any:53
            - tcp://any:53

        proxies:
          - name: TAILSCALE
            type: tailscale
            hostname: ipad-meho
            state-dir: tailscale/default
            accept-routes: true
            udp: true

        proxy-groups:
          - name: PROXY
            type: select
            proxies:
              - DIRECT
          - name: TAILNET
            type: select
            proxies:
              - TAILSCALE
              - DIRECT

        rules:
          - IP-CIDR,100.64.0.0/10,TAILNET,no-resolve
          - IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve
          - DOMAIN-SUFFIX,example.com,TAILNET
          - DOMAIN-SUFFIX,ts.net,TAILNET
          - DOMAIN-SUFFIX,cn,DIRECT
          - MATCH,PROXY
        """
    }

    private static func formatVLESSProxy(_ node: ParsedVLESSNode) -> [String] {
        var lines: [String] = [
            "  - name: \(yamlQuoted(node.name))",
            "    type: vless",
            "    server: \(yamlQuoted(node.server))",
            "    port: \(node.port)",
            "    uuid: \(yamlQuoted(node.uuid))",
            "    network: \(node.network)",
            "    udp: true"
        ]
        if node.security == "reality" {
            let sni = node.serverName.isEmpty ? node.server : node.serverName
            lines += [
                "    tls: true",
                "    servername: \(yamlQuoted(sni))",
                "    client-fingerprint: \(yamlQuoted(node.fingerprint))",
                "    reality-opts:",
                "      public-key: \(yamlQuoted(node.publicKey))",
                "      short-id: \(yamlQuoted(node.shortID))"
            ]
            if !node.flow.isEmpty {
                lines.append("    flow: \(yamlQuoted(node.flow))")
            }
        } else if node.security == "tls" {
            lines.append("    tls: true")
            if !node.serverName.isEmpty {
                lines.append("    servername: \(yamlQuoted(node.serverName))")
            }
            if !node.fingerprint.isEmpty {
                lines.append("    client-fingerprint: \(yamlQuoted(node.fingerprint))")
            }
            if !node.alpn.isEmpty {
                let list = node.alpn.map { yamlQuoted($0) }.joined(separator: ", ")
                lines.append("    alpn: [\(list)]")
            }
        }
        if node.network == "ws" {
            lines += [
                "    ws-opts:",
                "      path: \(yamlQuoted(node.wsPath))"
            ]
            let host = node.wsHost.isEmpty ? node.server : node.wsHost
            lines += [
                "      headers:",
                "        Host: \(yamlQuoted(host))"
            ]
        } else if node.network == "grpc" && !node.grpcServiceName.isEmpty {
            lines += [
                "    grpc-opts:",
                "      grpc-service-name: \(yamlQuoted(node.grpcServiceName))"
            ]
        }
        return lines
    }

    private static func formatTailscaleProxy(input: QuickSetupInput, controlURL: String) -> [String] {
        let hostname = input.tailscaleHostname.trimmingCharacters(in: .whitespacesAndNewlines)
        let authKey = input.headscaleAuthKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let exitNode = input.exitNode.trimmingCharacters(in: .whitespacesAndNewlines)

        var lines: [String] = [
            "  - name: TAILSCALE",
            "    type: tailscale",
            "    hostname: \(yamlQuoted(hostname.isEmpty ? "ipad-meho" : hostname))",
            "    state-dir: tailscale/default",
            "    accept-routes: \(input.acceptRoutes ? "true" : "false")",
            "    udp: true"
        ]
        if !controlURL.isEmpty {
            lines.append("    control-url: \(yamlQuoted(controlURL))")
        }
        if !authKey.isEmpty {
            lines.append("    auth-key: \(yamlQuoted(authKey))")
        }
        if !exitNode.isEmpty {
            lines.append("    exit-node: \(yamlQuoted(exitNode))")
        }
        return lines
    }

    private static func yamlQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
