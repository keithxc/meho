package com.keithxc.meho.core

import java.net.URI

/**
 * Surgical YAML helper matching iOS MehoYAMLConfigEditor.swift.
 * Reads and updates VLESS/Tailscale nodes, built-in rule switches, and Country GeoIP
 * direct rules while preserving custom sections (hosts, sniffer, tun, extra DNS entries).
 */
object MehoYAMLConfigEditor {
    val appleDirectRules = listOf(
        "DOMAIN-SUFFIX,apple.com,DIRECT",
        "DOMAIN-SUFFIX,icloud.com,DIRECT",
        "DOMAIN-SUFFIX,cdn-apple.com,DIRECT",
        "DOMAIN-SUFFIX,mzstatic.com,DIRECT",
        "DOMAIN-SUFFIX,aaplimg.com,DIRECT"
    )

    val cnAppsDirectRules = listOf(
        "DOMAIN-SUFFIX,qq.com,DIRECT",
        "DOMAIN-SUFFIX,weixin.qq.com,DIRECT",
        "DOMAIN-SUFFIX,wechat.com,DIRECT",
        "DOMAIN-SUFFIX,qpic.cn,DIRECT",
        "DOMAIN-SUFFIX,gtimg.cn,DIRECT",
        "DOMAIN-SUFFIX,xiaohongshu.com,DIRECT",
        "DOMAIN-SUFFIX,xhscdn.com,DIRECT",
        "DOMAIN-SUFFIX,taobao.com,DIRECT",
        "DOMAIN-SUFFIX,tmall.com,DIRECT",
        "DOMAIN-SUFFIX,alicdn.com,DIRECT",
        "DOMAIN-SUFFIX,aliyuncs.com,DIRECT",
        "DOMAIN-SUFFIX,alipay.com,DIRECT",
        "DOMAIN-SUFFIX,jd.com,DIRECT",
        "DOMAIN-SUFFIX,360buyimg.com,DIRECT",
        "DOMAIN-SUFFIX,bilibili.com,DIRECT",
        "DOMAIN-SUFFIX,hdslb.com,DIRECT",
        "DOMAIN-SUFFIX,biliapi.net,DIRECT",
        "DOMAIN-SUFFIX,douyin.com,DIRECT",
        "DOMAIN-SUFFIX,bytedance.com,DIRECT",
        "DOMAIN-SUFFIX,toutiao.com,DIRECT",
        "DOMAIN-SUFFIX,baidu.com,DIRECT",
        "DOMAIN-SUFFIX,bdstatic.com,DIRECT",
        "DOMAIN-SUFFIX,zhihu.com,DIRECT",
        "DOMAIN-SUFFIX,weibo.com,DIRECT",
        "DOMAIN-SUFFIX,163.com,DIRECT",
        "DOMAIN-SUFFIX,126.net,DIRECT",
        "DOMAIN-SUFFIX,meituan.com,DIRECT",
        "DOMAIN-SUFFIX,dianping.com,DIRECT",
        "DOMAIN-SUFFIX,steamcontent.com,DIRECT",
        "DOMAIN-SUFFIX,steamserver.net,DIRECT"
    )

    val overseasProxyRules = listOf(
        "DOMAIN-SUFFIX,google.com,PROXY",
        "DOMAIN-SUFFIX,googleapis.com,PROXY",
        "DOMAIN-SUFFIX,googlevideo.com,PROXY",
        "DOMAIN-SUFFIX,googleusercontent.com,PROXY",
        "DOMAIN-SUFFIX,gstatic.com,PROXY",
        "DOMAIN-SUFFIX,youtube.com,PROXY",
        "DOMAIN-SUFFIX,ytimg.com,PROXY",
        "DOMAIN-SUFFIX,youtu.be,PROXY",
        "DOMAIN-SUFFIX,github.com,PROXY",
        "DOMAIN-SUFFIX,githubusercontent.com,PROXY",
        "DOMAIN-SUFFIX,githubassets.com,PROXY",
        "DOMAIN-SUFFIX,x.com,PROXY",
        "DOMAIN-SUFFIX,twitter.com,PROXY",
        "DOMAIN-SUFFIX,twimg.com,PROXY",
        "DOMAIN-SUFFIX,t.co,PROXY",
        "DOMAIN-SUFFIX,openai.com,PROXY",
        "DOMAIN-SUFFIX,chatgpt.com,PROXY",
        "DOMAIN-SUFFIX,anthropic.com,PROXY",
        "DOMAIN-SUFFIX,claude.ai,PROXY",
        "DOMAIN-SUFFIX,telegram.org,PROXY",
        "DOMAIN-SUFFIX,t.me,PROXY",
        "DOMAIN-SUFFIX,discord.com,PROXY",
        "DOMAIN-SUFFIX,discordapp.com,PROXY",
        "DOMAIN-SUFFIX,reddit.com,PROXY",
        "DOMAIN-SUFFIX,redd.it,PROXY",
        "DOMAIN-SUFFIX,wikipedia.org,PROXY",
        "DOMAIN-SUFFIX,threads.net,PROXY",
        "DOMAIN-SUFFIX,instagram.com,PROXY",
        "DOMAIN-SUFFIX,bsky.app,PROXY"
    )

    val lanDirectRules = listOf(
        "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
        "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve",
        "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve",
        "IP-CIDR,169.254.0.0/16,DIRECT,no-resolve",
        "IP-CIDR6,::1/128,DIRECT,no-resolve",
        "IP-CIDR6,fc00::/7,DIRECT,no-resolve",
        "IP-CIDR6,fe80::/10,DIRECT,no-resolve",
        "DOMAIN-SUFFIX,local,DIRECT",
        "DOMAIN-SUFFIX,lan,DIRECT"
    )

    val invalidBlockRules = listOf(
        "DOMAIN-REGEX,^[^.]+$,REJECT",
        "DOMAIN-SUFFIX,example,REJECT",
        "DOMAIN-SUFFIX,invalid,REJECT",
        "IP-CIDR,192.0.2.0/24,REJECT,no-resolve",
        "IP-CIDR,198.51.100.0/24,REJECT,no-resolve",
        "IP-CIDR,203.0.113.0/24,REJECT,no-resolve",
        "IP-CIDR6,2001:db8::/32,REJECT,no-resolve"
    )

    data class ParsedNodes(
        val vless: List<EditableVLESSNode>,
        val tailscale: EditableTailscaleNode?
    )

    fun parseNodes(yaml: String): ParsedNodes {
        val blocks = extractListItems("proxies", yaml)
        val vlessNodes = mutableListOf<EditableVLESSNode>()
        var tsNode: EditableTailscaleNode? = null
        val detectedBaseDomain = detectMagicDNSBaseDomain(yaml) ?: "example.com"

        for (block in blocks) {
            val flat = parseFlatKV(block)
            when ((flat["type"] ?: "").lowercase()) {
                "vless" -> {
                    val isReality = block.contains("reality-opts:")
                    val isTLS = (flat["tls"] ?: "").equals("true", ignoreCase = true)
                    val security = when {
                        isReality -> "reality"
                        isTLS -> "tls"
                        else -> "none"
                    }
                    vlessNodes.add(
                        EditableVLESSNode(
                            originalName = flat["name"],
                            name = flat["name"] ?: "VLESS",
                            server = flat["server"] ?: "",
                            port = flat["port"]?.toIntOrNull() ?: 443,
                            uuid = flat["uuid"] ?: "",
                            network = flat["network"] ?: "tcp",
                            security = security,
                            serverName = flat["servername"] ?: "",
                            fingerprint = flat["client-fingerprint"] ?: "chrome",
                            publicKey = flat["public-key"] ?: "",
                            shortID = flat["short-id"] ?: "",
                            flow = flat["flow"] ?: "",
                            supportMLKEM768 = !(flat["support-x25519mlkem768"] ?: "true").equals("false", ignoreCase = true),
                            wsPath = flat["path"] ?: "/",
                            wsHost = flat["Host"] ?: "",
                            grpcServiceName = flat["grpc-service-name"] ?: ""
                        )
                    )
                }

                "tailscale" -> {
                    tsNode = EditableTailscaleNode(
                        name = flat["name"] ?: "TAILSCALE",
                        hostname = flat["hostname"] ?: "android-meho",
                        controlURL = flat["control-url"] ?: "",
                        authKey = flat["auth-key"] ?: "",
                        baseDomain = detectedBaseDomain,
                        exitNode = flat["exit-node"] ?: "",
                        acceptRoutes = !(flat["accept-routes"] ?: "true").equals("false", ignoreCase = true),
                        stateDir = flat["state-dir"] ?: "tailscale/default"
                    )
                }
            }
        }
        return ParsedNodes(vlessNodes, tsNode)
    }

    fun detectSwitches(yaml: String): BuiltinRuleSwitches {
        val rules = extractRules(yaml)
        val upperSet = rules.map { it.uppercase() }.toSet()

        var country = CountryDirectMode.NONE
        for (mode in CountryDirectMode.entries) {
            if (mode == CountryDirectMode.NONE) continue
            val prefix = "GEOIP,${mode.rawValue.uppercase()},DIRECT"
            if (upperSet.any { it.startsWith(prefix) }) {
                country = mode
                break
            }
        }

        return BuiltinRuleSwitches(
            countryMode = country,
            tailnetSplit = upperSet.any { it.contains("100.64.0.0/10,TAILNET") || it.contains("100.64.0.0/10,TAILSCALE") },
            lanDirect = upperSet.any { it.startsWith("IP-CIDR,192.168.0.0/16,DIRECT") },
            appleDirect = "DOMAIN-SUFFIX,APPLE.COM,DIRECT" in upperSet || "DOMAIN-SUFFIX,ICLOUD.COM,DIRECT" in upperSet,
            cnAppsDirect = "DOMAIN-SUFFIX,TAOBAO.COM,DIRECT" in upperSet ||
                "DOMAIN-SUFFIX,BILIBILI.COM,DIRECT" in upperSet ||
                "DOMAIN-SUFFIX,WECHAT.COM,DIRECT" in upperSet,
            overseasFastProxy = "DOMAIN-SUFFIX,GOOGLE.COM,PROXY" in upperSet || "DOMAIN-SUFFIX,GITHUB.COM,PROXY" in upperSet,
            blockInvalidDomains = "DOMAIN-SUFFIX,INVALID,REJECT" in upperSet || "DOMAIN-REGEX,^[^.]+$,REJECT" in upperSet,
            antiDNSLeak = yaml.contains("#PROXY")
        )
    }

    fun upsertVLESS(node: EditableVLESSNode, yaml: String): String {
        val rendered = formatVLESSBlock(node)
        val targetName = node.originalName ?: node.name
        val items = extractListItems("proxies", yaml).toMutableList()
        var replaced = false
        for (i in items.indices) {
            if (parseFlatKV(items[i])["name"] == targetName) {
                items[i] = rendered
                replaced = true
                break
            }
        }
        if (!replaced) {
            val tsIdx = items.indexOfFirst { (parseFlatKV(it)["type"] ?: "").equals("tailscale", ignoreCase = true) }
            if (tsIdx >= 0) items.add(tsIdx, rendered) else items.add(rendered)
        }
        var updated = replaceSection("proxies", renderListSection("proxies", items), yaml)
        updated = syncProxyGroups(updated)
        updated = ensureDirectBypassForServer(node.server, updated)
        return updated
    }

    fun deleteProxy(name: String, yaml: String): String {
        val items = extractListItems("proxies", yaml).filter { parseFlatKV(it)["name"] != name }
        var updated = replaceSection("proxies", renderListSection("proxies", items), yaml)
        updated = syncProxyGroups(updated)
        return updated
    }

    fun upsertTailscale(node: EditableTailscaleNode, yaml: String): String {
        val rendered = formatTailscaleBlock(node)
        val items = extractListItems("proxies", yaml).toMutableList()
        val idx = items.indexOfFirst { (parseFlatKV(it)["type"] ?: "").equals("tailscale", ignoreCase = true) }
        if (idx >= 0) items[idx] = rendered else items.add(rendered)
        var updated = replaceSection("proxies", renderListSection("proxies", items), yaml)
        updated = syncProxyGroups(updated)
        val ctrlHost = try {
            URI(node.controlURL.trim()).host
        } catch (_: Exception) {
            null
        }
        if (!ctrlHost.isNullOrEmpty()) {
            updated = ensureDirectBypassForServer(ctrlHost, updated)
        }
        updated = updateMagicDNSPolicy(node.baseDomain, node.name, updated)
        return updated
    }

    fun applyRuleSwitches(switches: BuiltinRuleSwitches, yaml: String): String {
        val currentRules = extractRules(yaml)
        val managed = (appleDirectRules + cnAppsDirectRules + overseasProxyRules + lanDirectRules + invalidBlockRules)
            .map { it.uppercase() }
            .toSet()

        val baseDomain = detectMagicDNSBaseDomain(yaml) ?: "example.com"
        val baseSuffixUpper = "DOMAIN-SUFFIX,${baseDomain.uppercase()},"
        val countryTLDs = CountryDirectMode.entries.mapNotNull { it.tldSuffix?.uppercase() }

        val preserved = mutableListOf<String>()
        for (rule in currentRules) {
            val up = rule.uppercase()
            if (up in managed) continue
            if (up == "MATCH,PROXY" || up == "MATCH,DIRECT") continue
            if (up.startsWith("GEOIP,") && up.endsWith(",DIRECT")) continue
            if (up.startsWith("IP-CIDR,100.64.0.0/10,")) continue
            if (up.startsWith("IP-CIDR6,FD7A:115C:A1E0::/48,")) continue
            if (up.startsWith("DOMAIN-SUFFIX,TS.NET,")) continue
            if (up.startsWith(baseSuffixUpper)) continue
            if (countryTLDs.any { up == "DOMAIN-SUFFIX,$it,DIRECT" }) continue
            preserved.add(rule)
        }

        val next = mutableListOf<String>()
        fun appendUnique(list: List<String>) {
            for (item in list) {
                if (next.none { it.equals(item, ignoreCase = true) }) {
                    next.add(item)
                }
            }
        }

        if (switches.tailnetSplit) {
            appendUnique(
                listOf(
                    "IP-CIDR,100.64.0.0/10,TAILNET,no-resolve",
                    "IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve",
                    "DOMAIN-SUFFIX,$baseDomain,TAILNET",
                    "DOMAIN-SUFFIX,ts.net,TAILNET"
                )
            )
        }
        if (switches.lanDirect) appendUnique(lanDirectRules)
        if (switches.blockInvalidDomains) appendUnique(invalidBlockRules)
        appendUnique(preserved)
        if (switches.appleDirect) appendUnique(appleDirectRules)
        if (switches.cnAppsDirect) appendUnique(cnAppsDirectRules)
        if (switches.overseasFastProxy) appendUnique(overseasProxyRules)
        switches.countryMode.tldSuffix?.let { tld ->
            appendUnique(listOf("DOMAIN-SUFFIX,$tld,DIRECT", "GEOIP,$tld,DIRECT"))
        }
        appendUnique(listOf("MATCH,PROXY"))

        var updated = replaceSection("rules", renderRulesSection(next), yaml)
        updated = updateAntiDNSLeak(switches.antiDNSLeak, updated)
        return updated
    }

    private fun syncProxyGroups(yaml: String): String {
        val parsed = parseNodes(yaml)
        val vlessNames = parsed.vless.map { it.name }
        val tsName = parsed.tailscale?.name

        val groups = extractListItems("proxy-groups", yaml)
        val otherGroups = groups.filter {
            val n = parseFlatKV(it)["name"] ?: ""
            n != "PROXY" && n != "TAILNET"
        }

        val newGroups = mutableListOf<String>()
        if (vlessNames.size > 1) {
            val lines = mutableListOf("- name: PROXY", "  type: fallback", "  proxies:")
            vlessNames.forEach { lines.add("  - ${quoted(it)}") }
            lines += listOf(
                "  url: https://www.gstatic.com/generate_204",
                "  interval: 60",
                "  timeout: 5000",
                "  max-failed-times: 2"
            )
            newGroups.add(lines.joinToString("\n"))
        } else {
            val lines = mutableListOf("- name: PROXY", "  type: select", "  proxies:")
            vlessNames.forEach { lines.add("  - ${quoted(it)}") }
            lines.add("  - DIRECT")
            newGroups.add(lines.joinToString("\n"))
        }

        if (tsName != null) {
            newGroups.add(
                listOf(
                    "- name: TAILNET",
                    "  type: select",
                    "  proxies:",
                    "  - ${quoted(tsName)}",
                    "  - DIRECT"
                ).joinToString("\n")
            )
        }
        newGroups.addAll(otherGroups)
        return replaceSection("proxy-groups", renderListSection("proxy-groups", newGroups), yaml)
    }

    private fun formatVLESSBlock(node: EditableVLESSNode): String {
        val lines = mutableListOf(
            "- name: ${quoted(node.name)}",
            "  type: vless",
            "  server: ${quoted(node.server)}",
            "  port: ${node.port}",
            "  uuid: ${quoted(node.uuid)}",
            "  network: ${node.network}",
            "  udp: true"
        )
        if (node.security == "reality") {
            val sni = node.serverName.ifEmpty { node.server }
            lines += listOf(
                "  tls: true",
                "  servername: ${quoted(sni)}",
                "  client-fingerprint: ${quoted(node.fingerprint)}",
                "  reality-opts:",
                "    public-key: ${quoted(node.publicKey)}",
                "    short-id: ${quoted(node.shortID)}",
                "    support-x25519mlkem768: ${if (node.supportMLKEM768) "true" else "false"}",
                "  spider-x: \"/\""
            )
            if (node.flow.isNotEmpty()) lines.add("  flow: ${quoted(node.flow)}")
        } else if (node.security == "tls") {
            lines.add("  tls: true")
            if (node.serverName.isNotEmpty()) lines.add("  servername: ${quoted(node.serverName)}")
            if (node.fingerprint.isNotEmpty()) lines.add("  client-fingerprint: ${quoted(node.fingerprint)}")
        }
        if (node.network == "ws") {
            lines += listOf(
                "  ws-opts:",
                "    path: ${quoted(node.wsPath)}",
                "    headers:",
                "      Host: ${quoted(node.wsHost.ifEmpty { node.server })}"
            )
        } else if (node.network == "grpc" && node.grpcServiceName.isNotEmpty()) {
            lines += listOf(
                "  grpc-opts:",
                "    grpc-service-name: ${quoted(node.grpcServiceName)}"
            )
        }
        return lines.joinToString("\n")
    }

    private fun formatTailscaleBlock(node: EditableTailscaleNode): String {
        val lines = mutableListOf(
            "- name: ${quoted(node.name)}",
            "  type: tailscale",
            "  hostname: ${quoted(node.hostname.ifEmpty { "android-meho" })}",
            "  state-dir: ${quoted(node.stateDir.ifEmpty { "tailscale/default" })}",
            "  accept-routes: ${if (node.acceptRoutes) "true" else "false"}",
            "  udp: true"
        )
        node.controlURL.trim().takeIf { it.isNotEmpty() }?.let { lines.add("  control-url: ${quoted(it)}") }
        node.authKey.trim().takeIf { it.isNotEmpty() }?.let { lines.add("  auth-key: ${quoted(it)}") }
        node.exitNode.trim().takeIf { it.isNotEmpty() }?.let { lines.add("  exit-node: ${quoted(it)}") }
        return lines.joinToString("\n")
    }

    private fun ensureDirectBypassForServer(host: String, yaml: String): String {
        val trimmed = host.trim()
        if (trimmed.isEmpty()) return yaml
        val rule = when {
            trimmed.contains(':') -> "IP-CIDR6,$trimmed/128,DIRECT,no-resolve"
            MehoRedactor.isIPv4(trimmed) -> "IP-CIDR,$trimmed/32,DIRECT,no-resolve"
            else -> "DOMAIN,$trimmed,DIRECT"
        }
        val rules = extractRules(yaml).toMutableList()
        if (rules.any { it.equals(rule, ignoreCase = true) }) return yaml
        val insertIdx = rules.indexOfFirst {
            it.uppercase().startsWith("GEOIP,") || it.uppercase().startsWith("MATCH,")
        }.let { if (it >= 0) it else rules.size }
        rules.add(insertIdx, rule)
        return replaceSection("rules", renderRulesSection(rules), yaml)
    }

    private fun updateMagicDNSPolicy(baseDomain: String, proxyName: String, yaml: String): String {
        val clean = baseDomain.trim().trim('.')
        if (clean.isEmpty()) return yaml
        val targetKey = "+.$clean"
        var found = false
        val out = yaml.split('\n').map { line ->
            if (line.contains("tailscale://") && !line.contains("ts.net")) {
                found = true
                "    \"$targetKey\": \"tailscale://$proxyName\""
            } else {
                line
            }
        }
        return if (found) out.joinToString("\n") else yaml
    }

    private fun updateAntiDNSLeak(enabled: Boolean, yaml: String): String =
        if (enabled) {
            yaml.replace("- https://1.1.1.1/dns-query\n", "- https://1.1.1.1/dns-query#PROXY\n")
                .replace("- https://8.8.8.8/dns-query\n", "- https://8.8.8.8/dns-query#PROXY\n")
        } else {
            yaml.replace("https://1.1.1.1/dns-query#PROXY", "https://1.1.1.1/dns-query")
                .replace("https://8.8.8.8/dns-query#PROXY", "https://8.8.8.8/dns-query")
        }

    private fun detectMagicDNSBaseDomain(yaml: String): String? {
        for (raw in yaml.split('\n')) {
            val line = raw.trim()
            if (line.contains("tailscale://")) {
                val colon = line.indexOf(':')
                if (colon > 0) {
                    val key = line.substring(0, colon).trim(' ', '"', '\'')
                    if (key.startsWith("+.") && key != "+.ts.net") return key.substring(2)
                }
            }
        }
        return null
    }

    private fun extractRules(yaml: String): List<String> {
        val slice = sectionRange("rules", yaml) ?: return emptyList()
        return slice.lines.mapNotNull { raw ->
            val t = raw.trim()
            if (!t.startsWith("- ")) return@mapNotNull null
            t.substring(2).trim(' ', '"', '\'')
        }
    }

    private fun renderRulesSection(rules: List<String>): String =
        (listOf("rules:") + rules.map { "- $it" }).joinToString("\n")

    private fun renderListSection(name: String, items: List<String>): String =
        (listOf("$name:") + items).joinToString("\n")

    private fun extractListItems(section: String, yaml: String): List<String> {
        val slice = sectionRange(section, yaml) ?: return emptyList()
        val items = mutableListOf<String>()
        val current = mutableListOf<String>()
        var itemIndent: Int? = null
        for (line in slice.lines) {
            val trimmed = line.trim()
            if (trimmed.isEmpty() || trimmed.startsWith("#")) continue
            val indent = line.takeWhile { it == ' ' }.length
            if (trimmed.startsWith("- ") && (itemIndent == null || indent == itemIndent)) {
                itemIndent = indent
                if (current.isNotEmpty()) {
                    items.add(normalizeItemIndent(current))
                    current.clear()
                }
                current.add(line)
            } else if (current.isNotEmpty()) {
                current.add(line)
            }
        }
        if (current.isNotEmpty()) items.add(normalizeItemIndent(current))
        return items
    }

    private fun normalizeItemIndent(lines: List<String>): String {
        val base = lines.firstOrNull()?.takeWhile { it == ' ' }?.length ?: 0
        return lines.joinToString("\n") { line ->
            val drop = minOf(base, line.takeWhile { it == ' ' }.length)
            line.substring(drop)
        }
    }

    private fun parseFlatKV(block: String): Map<String, String> {
        val out = mutableMapOf<String, String>()
        for (raw in block.split('\n')) {
            var t = raw.trim()
            if (t.startsWith("- ")) t = t.substring(2).trim()
            val idx = t.indexOf(':')
            if (idx <= 0) continue
            val key = t.substring(0, idx).trim()
            val value = t.substring(idx + 1).trim()
            if (value.isNotEmpty()) out[key] = value.trim('"', '\'')
        }
        return out
    }

    private data class SectionSlice(val startLine: Int, val endLine: Int, val lines: List<String>)

    private fun sectionRange(name: String, yaml: String): SectionSlice? {
        val lines = yaml.split('\n')
        val start = lines.indexOfFirst { it.trim() == "$name:" && !it.startsWith(" ") }
        if (start < 0) return null
        var end = start + 1
        while (end < lines.size) {
            val line = lines[end]
            if (line.isNotEmpty() && !line.startsWith(" ") && !line.startsWith("-") && !line.startsWith("#")) break
            end++
        }
        return SectionSlice(start, end, lines.subList(start + 1, end))
    }

    private fun replaceSection(name: String, replacement: String, yaml: String): String {
        val lines = yaml.split('\n').toMutableList()
        val slice = sectionRange(name, yaml)
        return if (slice != null) {
            val before = lines.subList(0, slice.startLine)
            val after = lines.subList(slice.endLine, lines.size)
            (before + replacement.split('\n') + after).joinToString("\n")
        } else {
            yaml + (if (yaml.endsWith("\n")) "" else "\n") + replacement + "\n"
        }
    }

    private fun quoted(value: String): String =
        "\"${value.replace("\\", "\\\\").replace("\"", "\\\"")}\""
}
