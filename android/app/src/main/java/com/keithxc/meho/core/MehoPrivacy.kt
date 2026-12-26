package com.keithxc.meho.core

import android.content.Context
import android.content.SharedPreferences

/**
 * Presentation-only privacy masking matching iOS MehoPrivacyStore (Nib style).
 * Masked by default on launch and re-masked automatically when leaving the app
 * so IPs, domains, ports, URLs, UUIDs, and keys never leak on screen or in screenshots.
 */
class MehoPrivacyStore(private val prefs: SharedPreferences? = null) {
    var maskByDefault: Boolean = prefs?.getBoolean(MASK_BY_DEFAULT_KEY, true) ?: true
        private set

    var isRevealed: Boolean = false
        private set

    private val listeners = mutableListOf<() -> Unit>()

    val isMasked: Boolean
        get() = maskByDefault && !isRevealed

    fun addListener(listener: () -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: () -> Unit) {
        listeners.remove(listener)
    }

    private fun notifyChanged() {
        listeners.toList().forEach { it() }
    }

    fun toggleReveal() {
        if (!maskByDefault) {
            isRevealed = false
            notifyChanged()
            return
        }
        isRevealed = !isRevealed
        notifyChanged()
    }

    fun reveal() {
        if (maskByDefault && !isRevealed) {
            isRevealed = true
            notifyChanged()
        }
    }

    fun hide() {
        if (isRevealed) {
            isRevealed = false
            notifyChanged()
        }
    }

    fun setMaskByDefault(enabled: Boolean) {
        maskByDefault = enabled
        isRevealed = false
        prefs?.edit()?.putBoolean(MASK_BY_DEFAULT_KEY, enabled)?.apply()
        notifyChanged()
    }

    fun endpoint(server: String, port: Int): String =
        if (isMasked) MehoRedactor.maskEndpoint(server, port) else "$server:$port"

    fun host(server: String): String =
        if (isMasked) MehoRedactor.maskHost(server) else server

    fun port(port: Int): String =
        if (isMasked) MehoRedactor.maskPort(port) else port.toString()

    fun domain(domain: String): String =
        if (isMasked) MehoRedactor.maskDomain(domain) else domain

    fun url(raw: String): String =
        if (isMasked) MehoRedactor.maskURL(raw) else raw

    fun secret(value: String): String =
        if (isMasked) MehoRedactor.maskSecret(value) else value

    fun text(raw: String): String =
        if (isMasked) MehoRedactor.redactText(raw) else raw

    fun yaml(raw: String): String =
        if (isMasked) MehoRedactor.redactYAML(raw) else raw

    companion object {
        const val MASK_BY_DEFAULT_KEY = "meho.privacy.maskByDefault.v1"

        fun create(context: Context): MehoPrivacyStore {
            val prefs = context.getSharedPreferences("meho_prefs", Context.MODE_PRIVATE)
            return MehoPrivacyStore(prefs)
        }
    }
}

object MehoRedactor {
    const val SECRET_MASK = "••••••••"
    const val PORT_MASK = "****"
    const val IPV4_MASK = "***.***.***.***"
    const val IPV6_MASK = "****:****::****"
    const val BRACKETED_IPV6_MASK = "[****::****]"

    private val nonDomainExtensions = setOf(
        "yaml", "yml", "metadb", "dat", "state", "log", "json",
        "txt", "swift", "kt", "go", "md", "plist", "mmdb"
    )

    private val sensitiveYAMLKeys = setOf(
        "server", "port", "uuid", "public-key", "short-id", "servername", "sni",
        "control-url", "auth-key", "password", "secret", "base-domain",
        "exit-node", "private-key", "pre-shared-key",
        "mixed-port", "socks-port", "redir-port", "tproxy-port", "external-controller"
    )

    private val secretOnlyYAMLKeys = setOf(
        "uuid", "public-key", "short-id", "auth-key", "password", "secret", "private-key", "pre-shared-key"
    )

    private val portYAMLKeys = setOf(
        "port", "mixed-port", "socks-port", "redir-port", "tproxy-port"
    )

    private val urlRegex = Regex(
        """\b(?:https?|vless|vmess|trojan|ss|ssr|hysteria2?|tuic|wss?|tls|quic|socks5?)://[^\s)\]}\"'<>]+""",
        RegexOption.IGNORE_CASE
    )

    private val bracketedIPv6Regex = Regex("""\[([0-9a-fA-F:]{2,45})\](?::(\d{1,5}))?""")

    private val bareIPv6Regex = Regex(
        """(?<![0-9a-fA-F:])(?:(?:[0-9a-fA-F]{1,4}:){3,8}[0-9a-fA-F]{1,4}|(?:[0-9a-fA-F]{1,4}:){1,6}:[0-9a-fA-F]{0,4}(?::[0-9a-fA-F]{1,4}){0,5}|::(?:[0-9a-fA-F]{1,4}:){0,5}[0-9a-fA-F]{1,4})(?:/\d{1,3})?(?![0-9a-fA-F:])"""
    )

    private val ipv4Regex = Regex(
        """(?<![0-9.])(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)(?::(\d{1,5})|/(\d{1,2}))?(?![0-9.])"""
    )

    private val uuidRegex = Regex("""\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b""")

    private val tsKeyRegex = Regex("""\b(?:tskey-[A-Za-z0-9_-]{4,}|(nodekey|mkey|discokey|privkey):[0-9a-fA-F]{6,})\b""")

    private val domainRegex = Regex(
        """(?<![A-Za-z0-9_@/\-])((?:[+*]\.)?(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+([a-zA-Z]{2,24}))(?::(\d{1,5}))?(?![A-Za-z0-9_/\-])"""
    )

    private val kvPortRegex = Regex(
        """(?i)\b(port|listen|socks-port|mixed-port|redir-port|tproxy-port)(\s*[:=]\s*)([0-9]{1,5}|:[0-9]{1,5})\b"""
    )

    private val yamlKeyLineRegex = Regex("""^(\s*(?:-\s+)?)([A-Za-z0-9_-]+)(\s*:\s*)(.+?)\s*$""")

    private val yamlFlowKVRegex = Regex(
        """(?i)\b(public-key|short-id|auth-key|password|secret|private-key|pre-shared-key|servername|sni|server|base-domain|control-url|exit-node)(\s*:\s*)(\"[^\"]*\"|'[^']*'|[^,}\]\s]+)"""
    )

    fun isIPv4(raw: String): Boolean {
        val trimmed = raw.trim()
        val parts = trimmed.split('.')
        if (parts.size != 4) return false
        return parts.all { seg ->
            seg.isNotEmpty() && seg.all { it.isDigit() } && seg.toIntOrNull()?.let { it in 0..255 } == true
        }
    }

    fun isIPv6(raw: String): Boolean {
        val trimmed = raw.trim().trim('[', ']')
        if (trimmed.count { it == ':' } < 2) return false
        return trimmed.all { ch -> ch in '0'..'9' || ch in 'a'..'f' || ch in 'A'..'F' || ch == ':' || ch == '.' }
    }

    fun maskHost(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        if (isIPv4(trimmed)) return IPV4_MASK
        if (isIPv6(trimmed)) return BRACKETED_IPV6_MASK
        return maskDomain(trimmed)
    }

    fun maskPort(port: Int): String = if (port > 0) PORT_MASK else "—"

    fun maskEndpoint(server: String, port: Int): String {
        val maskedHost = maskHost(server)
        return if (maskedHost.isEmpty()) PORT_MASK else "$maskedHost:$PORT_MASK"
    }

    fun maskDomain(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        var prefix = ""
        var body = trimmed
        if (body.startsWith("*.") || body.startsWith("+.")) {
            prefix = body.substring(0, 2)
            body = body.substring(2)
        }
        val labels = body.split('.').filter { it.isNotEmpty() }
        return when {
            labels.size >= 3 -> "$prefix***.****.***"
            labels.size == 2 -> "$prefix***.***"
            else -> "${prefix}****"
        }
    }

    fun maskSecret(raw: String): String = if (raw.trim().isEmpty()) "" else SECRET_MASK

    fun maskURL(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return ""
        val schemeIdx = trimmed.indexOf("://")
        if (schemeIdx < 0) return maskHost(trimmed)
        val scheme = trimmed.substring(0, schemeIdx)
        val afterScheme = trimmed.substring(schemeIdx + 3)

        val splitIdx = afterScheme.indexOfFirst { it == '/' || it == '?' || it == '#' }
        val authority = if (splitIdx >= 0) afterScheme.substring(0, splitIdx) else afterScheme
        val suffix = if (splitIdx >= 0) afterScheme.substring(splitIdx) else ""

        val hasUserInfo = authority.contains('@')
        val hostPort = if (hasUserInfo) authority.substringAfter('@') else authority

        var hostPart = hostPort
        var hasPort = false
        if (hostPort.startsWith("[")) {
            val closeBracket = hostPort.indexOf(']')
            if (closeBracket >= 0) {
                hostPart = hostPort.substring(0, closeBracket + 1)
                val afterBracket = hostPort.substring(closeBracket + 1)
                hasPort = afterBracket.startsWith(":") && afterBracket.length > 1
            }
        } else {
            val colon = hostPort.lastIndexOf(':')
            if (colon >= 0) {
                val candidate = hostPort.substring(colon + 1)
                if (candidate.isNotEmpty() && candidate.all { it.isDigit() }) {
                    hostPart = hostPort.substring(0, colon)
                    hasPort = true
                }
            }
        }

        val maskedHost = maskHost(hostPart)
        val userPrefix = if (hasUserInfo) "****@" else ""
        val portSuffix = if (hasPort) ":$PORT_MASK" else ""
        val pathSuffix = if (suffix.isEmpty() || suffix == "/") "" else "/****"
        return "$scheme://$userPrefix$maskedHost$portSuffix$pathSuffix"
    }

    fun redactText(input: String): String {
        if (input.isEmpty()) return input
        var result = input

        result = urlRegex.replace(result) { match -> maskURL(match.value) }

        result = bracketedIPv6Regex.replace(result) { match ->
            val inner = match.groupValues[1]
            if (!isIPv6(inner)) return@replace match.value
            val hasPort = match.groupValues[2].isNotEmpty()
            if (hasPort) "$BRACKETED_IPV6_MASK:$PORT_MASK" else BRACKETED_IPV6_MASK
        }

        result = bareIPv6Regex.replace(result) { match ->
            val token = match.value
            when {
                token.contains('/') -> "$IPV6_MASK/**"
                token.count { it == ':' } >= 8 && !token.contains("::") -> "$IPV6_MASK:$PORT_MASK"
                else -> IPV6_MASK
            }
        }

        result = ipv4Regex.replace(result) { match ->
            when {
                match.groupValues[1].isNotEmpty() -> "$IPV4_MASK:$PORT_MASK"
                match.groupValues[2].isNotEmpty() -> "$IPV4_MASK/**"
                else -> IPV4_MASK
            }
        }

        result = uuidRegex.replace(result, "••••••••-••••")

        result = tsKeyRegex.replace(result) { match ->
            val prefix = match.groupValues[1]
            if (prefix.isNotEmpty()) "$prefix:••••" else "tskey-••••"
        }

        result = domainRegex.replace(result) { match ->
            val domainToken = match.groupValues[1]
            val tld = match.groupValues[2].lowercase()
            if (tld in nonDomainExtensions) return@replace match.value
            val masked = maskDomain(domainToken)
            if (match.groupValues[3].isNotEmpty()) "$masked:$PORT_MASK" else masked
        }

        result = kvPortRegex.replace(result) { match ->
            "${match.groupValues[1]}${match.groupValues[2]}$PORT_MASK"
        }

        return result
    }

    fun redactYAML(yaml: String): String {
        if (yaml.isEmpty()) return yaml
        return yaml.split('\n').joinToString("\n") { line ->
            val trimmed = line.trim()
            if (trimmed.isEmpty() || trimmed.startsWith("#")) {
                return@joinToString redactText(line)
            }
            val keyMatch = yamlKeyLineRegex.matchEntire(line)
            if (keyMatch != null) {
                val prefix = keyMatch.groupValues[1]
                val key = keyMatch.groupValues[2]
                val sep = keyMatch.groupValues[3]
                val value = keyMatch.groupValues[4]
                val keyLower = key.lowercase()
                if (keyLower in sensitiveYAMLKeys && value.isNotEmpty()) {
                    val cleanVal = value.trim('"', '\'', ' ')
                    if (cleanVal.isEmpty()) return@joinToString "$prefix$key$sep$value"
                    if (keyLower in portYAMLKeys) return@joinToString "$prefix$key$sep$PORT_MASK"
                    if (keyLower in secretOnlyYAMLKeys) return@joinToString "$prefix$key$sep\"$SECRET_MASK\""
                    if (keyLower == "control-url") return@joinToString "$prefix$key$sep\"${maskURL(cleanVal)}\""
                    if (keyLower == "server" || keyLower == "servername" || keyLower == "sni" ||
                        keyLower == "base-domain" || keyLower == "exit-node"
                    ) {
                        return@joinToString "$prefix$key$sep\"${maskHost(cleanVal)}\""
                    }
                    return@joinToString "$prefix$key$sep\"${redactText(cleanVal)}\""
                }
            }
            val flowRedacted = yamlFlowKVRegex.replace(line) { match ->
                val key = match.groupValues[1]
                val sep = match.groupValues[2]
                val cleanVal = match.groupValues[3].trim('"', '\'', ' ')
                val keyLower = key.lowercase()
                when {
                    keyLower in secretOnlyYAMLKeys -> "$key$sep\"$SECRET_MASK\""
                    keyLower == "control-url" -> "$key$sep\"${maskURL(cleanVal)}\""
                    else -> "$key$sep\"${maskHost(cleanVal)}\""
                }
            }
            redactText(flowRedacted)
        }
    }
}
