package com.keithxc.meho.core

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

enum class RoutingMode(val rawValue: String, val title: String, val subtitle: String) {
    RULE("rule", "Rule", "Split traffic across VLESS, Tailscale, and Direct"),
    GLOBAL("global", "Global", "Route all non-LAN traffic through proxy"),
    DIRECT("direct", "Direct", "Bypass proxy rules and send traffic direct");

    fun next(): RoutingMode = when (this) {
        RULE -> GLOBAL
        GLOBAL -> DIRECT
        DIRECT -> RULE
    }

    companion object {
        fun fromRaw(raw: String?): RoutingMode =
            entries.firstOrNull { it.rawValue.equals(raw?.trim(), ignoreCase = true) } ?: RULE
    }
}

enum class CountryDirectMode(
    val rawValue: String,
    val title: String,
    val shortLabel: String,
    val subtitle: String
) {
    CN("cn", "China (CN)", "CN Direct", "mynix CN rules · GEOSITE/GEOIP,cn + domestic DoH"),
    HK("hk", "Hong Kong (HK)", "HK Direct", "GEOIP,hk + .hk direct using geoip.metadb"),
    TW("tw", "Taiwan (TW)", "TW Direct", "GEOIP,tw + .tw direct using geoip.metadb"),
    JP("jp", "Japan (JP)", "JP Direct", "GEOIP,jp + .jp direct using geoip.metadb"),
    SG("sg", "Singapore (SG)", "SG Direct", "GEOIP,sg + .sg direct using geoip.metadb"),
    US("us", "United States (US)", "US Direct", "GEOIP,us + .us direct using geoip.metadb"),
    TH("th", "Thailand (TH)", "TH Direct", "GEOIP,th + .th direct using geoip.metadb"),
    MY("my", "Malaysia (MY)", "MY Direct", "GEOIP,my + .my direct using geoip.metadb"),
    NONE("none", "Global Proxy (No Country Direct)", "Global", "Skip country GeoIP direct; route non-LAN via PROXY");

    val tldSuffix: String?
        get() = if (this == NONE) null else rawValue

    companion object {
        fun fromRaw(raw: String?): CountryDirectMode =
            entries.firstOrNull { it.rawValue.equals(raw?.trim(), ignoreCase = true) } ?: CN
    }
}

data class BuiltinRuleSwitches(
    val countryMode: CountryDirectMode = CountryDirectMode.CN,
    val tailnetSplit: Boolean = true,
    val lanDirect: Boolean = true,
    val appleDirect: Boolean = true,
    val cnAppsDirect: Boolean = true,
    val overseasFastProxy: Boolean = true,
    val blockInvalidDomains: Boolean = true,
    val antiDNSLeak: Boolean = true
)

data class EditableVLESSNode(
    val originalName: String? = null,
    val name: String = "",
    val server: String = "",
    val port: Int = 443,
    val uuid: String = "",
    val network: String = "tcp",
    val security: String = "reality",
    val serverName: String = "swdist.apple.com",
    val fingerprint: String = "chrome",
    val publicKey: String = "",
    val shortID: String = "",
    val flow: String = "xtls-rprx-vision",
    val supportMLKEM768: Boolean = true,
    val wsPath: String = "/",
    val wsHost: String = "",
    val grpcServiceName: String = ""
) {
    val stableId: String get() = originalName ?: name

    companion object {
        fun fromParsed(parsed: ParsedVLESSNode, originalName: String? = null): EditableVLESSNode =
            EditableVLESSNode(
                originalName = originalName,
                name = parsed.name,
                server = parsed.server,
                port = parsed.port,
                uuid = parsed.uuid,
                network = parsed.network,
                security = parsed.security.ifEmpty { "reality" },
                serverName = parsed.serverName,
                fingerprint = parsed.fingerprint.ifEmpty { "chrome" },
                publicKey = parsed.publicKey,
                shortID = parsed.shortID,
                flow = parsed.flow,
                supportMLKEM768 = true,
                wsPath = parsed.wsPath,
                wsHost = parsed.wsHost,
                grpcServiceName = parsed.grpcServiceName
            )
    }
}

data class EditableTailscaleNode(
    val name: String = "TAILSCALE",
    val hostname: String = "android-meho",
    val controlURL: String = "",
    val authKey: String = "",
    val baseDomain: String = "example.com",
    val exitNode: String = "",
    val acceptRoutes: Boolean = true,
    val stateDir: String = "tailscale/default"
)

data class MehoPlaneState(
    val proxyEnabled: Boolean = true,
    val tailnetEnabled: Boolean = true,
    val lastActiveProxy: Boolean = true,
    val lastActiveTailnet: Boolean = true
) {
    val isAnyEnabled: Boolean get() = proxyEnabled || tailnetEnabled
    val isSplitTunnel: Boolean get() = !proxyEnabled && tailnetEnabled

    fun withPlanes(proxy: Boolean, tailnet: Boolean): MehoPlaneState =
        if (proxy || tailnet) {
            copy(
                proxyEnabled = proxy,
                tailnetEnabled = tailnet,
                lastActiveProxy = proxy,
                lastActiveTailnet = tailnet
            )
        } else {
            copy(proxyEnabled = false, tailnetEnabled = false)
        }

    fun restoredLastActive(): MehoPlaneState =
        if (lastActiveProxy || lastActiveTailnet) {
            copy(proxyEnabled = lastActiveProxy, tailnetEnabled = lastActiveTailnet)
        } else {
            MehoPlaneState(true, true, true, true)
        }

    val connectedTitle: String
        get() = when {
            proxyEnabled && tailnetEnabled -> "Connected"
            !proxyEnabled && tailnetEnabled -> "Tailnet Only"
            proxyEnabled && !tailnetEnabled -> "Proxy Only"
            else -> "Disconnected"
        }

    val shortSummary: String
        get() = when {
            proxyEnabled && tailnetEnabled -> "Proxy · Tailnet"
            !proxyEnabled && tailnetEnabled -> "Tailnet · Split"
            proxyEnabled && !tailnetEnabled -> "Proxy Only"
            else -> "Standby"
        }
}

data class TunSettingsResponse(
    val ok: Boolean,
    val error: String? = null,
    val inet4: String = "198.18.0.1",
    val inet4Prefix: Int = 16,
    val inet6: String = "fdfe:dcba:9876::1",
    val inet6Prefix: Int = 126,
    val dnsServer: String = "198.18.0.2",
    val mtu: Int = 1500,
    val tailscaleProxies: List<String> = emptyList(),
    val proxyEnabled: Boolean = true,
    val tailnetEnabled: Boolean = true,
    val splitTunnel: Boolean = false,
    val tailnetDomains: List<String> = emptyList()
) {
    companion object {
        fun fromJson(raw: String): TunSettingsResponse {
            val obj = JSONObject(raw)
            return TunSettingsResponse(
                ok = obj.optBoolean("ok", false),
                error = obj.optString("error").takeIf { it.isNotEmpty() },
                inet4 = obj.optString("inet4", "198.18.0.1"),
                inet4Prefix = obj.optInt("inet4Prefix", 16),
                inet6 = obj.optString("inet6", "fdfe:dcba:9876::1"),
                inet6Prefix = obj.optInt("inet6Prefix", 126),
                dnsServer = obj.optString("dnsServer", "198.18.0.2"),
                mtu = obj.optInt("mtu", 1500),
                tailscaleProxies = obj.optJSONArray("tailscaleProxies").toStringList(),
                proxyEnabled = obj.optBoolean("proxyEnabled", true),
                tailnetEnabled = obj.optBoolean("tailnetEnabled", true),
                splitTunnel = obj.optBoolean("splitTunnel", false),
                tailnetDomains = obj.optJSONArray("tailnetDomains").toStringList()
            )
        }
    }
}

data class TunnelStatus(
    val ok: Boolean = true,
    val running: Boolean = false,
    val mode: String = "rule",
    val mihomoVersion: String = "v1.19.36",
    val uptimeSeconds: Long = 0,
    val upSpeed: Long = 0,
    val downSpeed: Long = 0,
    val upTotal: Long = 0,
    val downTotal: Long = 0,
    val connectionsCount: Int = 0,
    val goMemoryBytes: Long = 0,
    val memoryLimitBytes: Long = MehoConfig.MEMORY_GAUGE_LIMIT_BYTES,
    val tailscaleProxies: List<String> = emptyList(),
    val tailscaleAuthUrl: String? = null,
    val tailscaleNote: String? = null,
    val proxyEnabled: Boolean = false,
    val tailnetEnabled: Boolean = false,
    val splitTunnel: Boolean = false,
    val lastError: String? = null
) {
    val routingMode: RoutingMode get() = RoutingMode.fromRaw(mode)

    companion object {
        val IDLE = TunnelStatus()

        fun fromJson(raw: String): TunnelStatus {
            val obj = JSONObject(raw)
            return TunnelStatus(
                ok = obj.optBoolean("ok", false),
                running = obj.optBoolean("running", false),
                mode = obj.optString("mode", "rule"),
                mihomoVersion = obj.optString("mihomoVersion", "v1.19.36"),
                uptimeSeconds = obj.optLong("uptimeSeconds", 0),
                upSpeed = obj.optLong("upSpeed", 0),
                downSpeed = obj.optLong("downSpeed", 0),
                upTotal = obj.optLong("upTotal", 0),
                downTotal = obj.optLong("downTotal", 0),
                connectionsCount = obj.optInt("connectionsCount", 0),
                goMemoryBytes = obj.optLong("goMemoryBytes", 0),
                memoryLimitBytes = MehoConfig.MEMORY_GAUGE_LIMIT_BYTES,
                tailscaleProxies = obj.optJSONArray("tailscaleProxies").toStringList(),
                tailscaleAuthUrl = obj.optString("tailscaleAuthUrl").takeIf { it.isNotEmpty() },
                tailscaleNote = obj.optString("tailscaleNote").takeIf { it.isNotEmpty() },
                proxyEnabled = obj.optBoolean("proxyEnabled", false),
                tailnetEnabled = obj.optBoolean("tailnetEnabled", false),
                splitTunnel = obj.optBoolean("splitTunnel", false),
                lastError = obj.optString("lastError").takeIf { it.isNotEmpty() }
            )
        }
    }
}

data class ProxyItem(
    val name: String,
    val type: String,
    val now: String? = null,
    val all: List<String> = emptyList(),
    val alive: Boolean = false,
    val delay: Int = 0,
    val selectable: Boolean = false,
    val isGroup: Boolean = false
) {
    companion object {
        fun fromJsonObject(obj: JSONObject): ProxyItem = ProxyItem(
            name = obj.optString("name", ""),
            type = obj.optString("type", ""),
            now = obj.optString("now").takeIf { it.isNotEmpty() },
            all = obj.optJSONArray("all").toStringList(),
            alive = obj.optBoolean("alive", false),
            delay = obj.optInt("delay", 0),
            selectable = obj.optBoolean("selectable", false),
            isGroup = obj.optBoolean("isGroup", false)
        )
    }
}

data class ProxiesResponse(
    val ok: Boolean,
    val error: String? = null,
    val groups: List<ProxyItem> = emptyList(),
    val nodes: List<ProxyItem> = emptyList()
) {
    companion object {
        fun fromJson(raw: String): ProxiesResponse {
            val obj = JSONObject(raw)
            return ProxiesResponse(
                ok = obj.optBoolean("ok", false),
                error = obj.optString("error").takeIf { it.isNotEmpty() },
                groups = obj.optJSONArray("groups").toProxyList(),
                nodes = obj.optJSONArray("nodes").toProxyList()
            )
        }
    }
}

data class DelayResponse(
    val ok: Boolean,
    val proxy: String? = null,
    val delay: Int = 0,
    val error: String? = null
) {
    companion object {
        fun fromJson(raw: String): DelayResponse {
            val obj = JSONObject(raw)
            return DelayResponse(
                ok = obj.optBoolean("ok", false),
                proxy = obj.optString("proxy").takeIf { it.isNotEmpty() },
                delay = obj.optInt("delay", 0),
                error = obj.optString("error").takeIf { it.isNotEmpty() }
            )
        }
    }
}

data class LogEntry(
    val id: Long,
    val timestamp: String,
    val level: String,
    val message: String
)

data class LogsResponse(
    val ok: Boolean,
    val error: String? = null,
    val entries: List<LogEntry> = emptyList(),
    val tailscaleAuthUrl: String? = null,
    val tailscaleNote: String? = null
) {
    companion object {
        fun fromJson(raw: String): LogsResponse {
            val obj = JSONObject(raw)
            val arr = obj.optJSONArray("entries")
            val entries = buildList {
                if (arr != null) {
                    for (i in 0 until arr.length()) {
                        val item = arr.optJSONObject(i) ?: continue
                        add(
                            LogEntry(
                                id = item.optLong("id", 0),
                                timestamp = item.optString("timestamp", ""),
                                level = item.optString("level", "info"),
                                message = item.optString("message", "")
                            )
                        )
                    }
                }
            }
            return LogsResponse(
                ok = obj.optBoolean("ok", false),
                error = obj.optString("error").takeIf { it.isNotEmpty() },
                entries = entries,
                tailscaleAuthUrl = obj.optString("tailscaleAuthUrl").takeIf { it.isNotEmpty() },
                tailscaleNote = obj.optString("tailscaleNote").takeIf { it.isNotEmpty() }
            )
        }
    }
}

data class MehoWidgetSnapshot(
    val connected: Boolean = false,
    val transitioning: Boolean = false,
    val proxyEnabled: Boolean = false,
    val tailnetEnabled: Boolean = false,
    val splitTunnel: Boolean = false,
    val statusText: String = "Disconnected",
    val routingMode: RoutingMode = RoutingMode.RULE,
    val countryCode: String = "CN",
    val activeProxyName: String = "PROXY",
    val activeProxyDelayMs: Int = 0,
    val tailscaleHostname: String = "android-meho",
    val tailscaleDelayMs: Int = 0,
    val downSpeed: Long = 0,
    val upSpeed: Long = 0,
    val uptimeSeconds: Long = 0,
    val connectionsCount: Int = 0,
    val memoryBytes: Long = 0,
    val memoryLimitBytes: Long = MehoConfig.MEMORY_GAUGE_LIMIT_BYTES
) {
    val memoryRatio: Double
        get() = (memoryBytes.toDouble() / memoryLimitBytes.coerceAtLeast(1L).toDouble()).coerceIn(0.0, 1.0)

    val planeSummary: String
        get() = when {
            !connected -> "Standby"
            proxyEnabled && tailnetEnabled -> "Proxy · Tailnet"
            !proxyEnabled && tailnetEnabled -> "Tailnet · Split"
            proxyEnabled && !tailnetEnabled -> "Proxy Only"
            else -> "Standby"
        }
}

enum class LogLevelFilter(val title: String) {
    ALL("All"),
    INFO("Info+"),
    WARNING("Warn+"),
    ERROR("Errors")
}

object MehoFormat {
    fun bytes(value: Long): String {
        val b = value.coerceAtLeast(0L).toDouble()
        return when {
            b < 1024.0 -> "${b.toInt()} B"
            b < 1024.0 * 1024.0 -> String.format(Locale.US, "%.1f KB", b / 1024.0)
            b < 1024.0 * 1024.0 * 1024.0 -> String.format(Locale.US, "%.1f MB", b / (1024.0 * 1024.0))
            else -> String.format(Locale.US, "%.2f GB", b / (1024.0 * 1024.0 * 1024.0))
        }
    }

    fun speed(bytesPerSecond: Long): String = "${bytes(bytesPerSecond)}/s"

    fun megabytes(value: Long): String =
        String.format(Locale.US, "%.1f MB", value.coerceAtLeast(0L).toDouble() / (1024.0 * 1024.0))

    fun uptime(seconds: Long): String {
        val s = seconds.coerceAtLeast(0L)
        val hours = s / 3600L
        val minutes = (s % 3600L) / 60L
        val secs = s % 60L
        return if (hours > 0L) {
            String.format(Locale.US, "%dh %02dm %02ds", hours, minutes, secs)
        } else {
            String.format(Locale.US, "%02dm %02ds", minutes, secs)
        }
    }
}

private fun JSONArray?.toStringList(): List<String> {
    if (this == null) return emptyList()
    return buildList(length()) {
        for (i in 0 until length()) {
            val s = optString(i)
            if (s.isNotEmpty()) add(s)
        }
    }
}

private fun JSONArray?.toProxyList(): List<ProxyItem> {
    if (this == null) return emptyList()
    return buildList(length()) {
        for (i in 0 until length()) {
            val obj = optJSONObject(i) ?: continue
            add(ProxyItem.fromJsonObject(obj))
        }
    }
}
