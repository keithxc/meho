package com.keithxc.meho.core

import java.net.URI
import java.net.URLDecoder

data class ParsedVLESSNode(
    val name: String,
    val server: String,
    val port: Int,
    val uuid: String,
    val network: String,
    val security: String,
    val serverName: String,
    val fingerprint: String,
    val publicKey: String,
    val shortID: String,
    val flow: String,
    val wsPath: String,
    val wsHost: String,
    val grpcServiceName: String,
    val alpn: List<String>
)

object MehoQuickConfig {
    fun parseVLESS(rawURI: String): ParsedVLESSNode {
        val trimmed = rawURI.trim()
        require(trimmed.lowercase().startsWith("vless://")) { "Invalid VLESS URI: Must start with vless://" }
        val uri = try {
            URI(trimmed)
        } catch (e: Exception) {
            throw IllegalArgumentException("Invalid VLESS URI: ${e.message}")
        }
        val uuid = uri.userInfo?.takeIf { it.isNotEmpty() }
            ?: throw IllegalArgumentException("Invalid VLESS URI: Missing UUID")
        val rawHost = uri.host?.takeIf { it.isNotEmpty() }
            ?: throw IllegalArgumentException("Invalid VLESS URI: Missing server host")
        val host = rawHost.trim('[', ']')
        val port = if (uri.port > 0) uri.port else 443

        val query = mutableMapOf<String, String>()
        uri.rawQuery?.split('&')?.forEach { pair ->
            if (pair.isEmpty()) return@forEach
            val idx = pair.indexOf('=')
            val key = decodePart(if (idx >= 0) pair.substring(0, idx) else pair).lowercase()
            val value = if (idx >= 0) decodePart(pair.substring(idx + 1)) else ""
            query[key] = value
        }

        val fragment = uri.rawFragment?.let { decodePart(it).trim() }
        val name = if (!fragment.isNullOrEmpty()) fragment else "VLESS-Edge"
        val alpn = (query["alpn"] ?: "")
            .split(',')
            .map { it.trim() }
            .filter { it.isNotEmpty() }

        return ParsedVLESSNode(
            name = name,
            server = host,
            port = port,
            uuid = uuid,
            network = query["type"]?.takeIf { it.isNotEmpty() } ?: "tcp",
            security = (query["security"] ?: "").lowercase(),
            serverName = query["sni"] ?: "",
            fingerprint = query["fp"]?.takeIf { it.isNotEmpty() } ?: "chrome",
            publicKey = query["pbk"] ?: "",
            shortID = query["sid"] ?: "",
            flow = query["flow"] ?: "",
            wsPath = query["path"]?.takeIf { it.isNotEmpty() } ?: "/",
            wsHost = query["host"] ?: "",
            grpcServiceName = query["servicename"] ?: "",
            alpn = alpn
        )
    }

    fun starterTemplateYAML(): String = """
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
    hostname: android-meho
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
""".trimIndent() + "\n"

    private fun decodePart(raw: String): String = try {
        URLDecoder.decode(raw, "UTF-8")
    } catch (_: Exception) {
        raw
    }
}
