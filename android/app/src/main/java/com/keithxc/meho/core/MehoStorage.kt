package com.keithxc.meho.core

import android.content.Context
import org.json.JSONObject
import java.io.File

class MehoStorage(context: Context) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("meho_prefs", Context.MODE_PRIVATE)

    val homeDir: File
        get() = File(appContext.filesDir, "meho").apply {
            if (!exists()) mkdirs()
        }

    val configFile: File get() = File(homeDir, "config.yaml")
    val geoIPFile: File get() = File(homeDir, "geoip.metadb")
    val geoSiteFile: File get() = File(homeDir, "geosite.dat")
    val tailscaleStateDir: File get() = File(homeDir, "tailscale")

    fun loadConfig(): String {
        val file = configFile
        if (!file.exists()) {
            val starter = MehoQuickConfig.starterTemplateYAML()
            saveConfig(starter)
            return starter
        }
        return runCatching { file.readText(Charsets.UTF_8) }
            .getOrElse { MehoQuickConfig.starterTemplateYAML() }
    }

    fun saveConfig(yaml: String) {
        val dir = homeDir
        val tmp = File(dir, "config.yaml.tmp")
        tmp.writeText(yaml, Charsets.UTF_8)
        setOwnerOnly(tmp)
        if (!tmp.renameTo(configFile)) {
            configFile.writeText(yaml, Charsets.UTF_8)
            tmp.delete()
        }
        setOwnerOnly(configFile)
    }

    fun geoIPSizeBytes(): Long? = geoIPFile.takeIf { it.isFile && it.length() > 0 }?.length()

    fun geoSiteSizeBytes(): Long? = geoSiteFile.takeIf { it.isFile && it.length() > 0 }?.length()

    fun clearTailscaleState() {
        val dir = tailscaleStateDir
        if (dir.exists()) {
            dir.deleteRecursively()
        }
    }

    fun loadAutoReconnect(): Boolean = prefs.getBoolean(KEY_AUTO_RECONNECT, false)

    fun saveAutoReconnect(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_AUTO_RECONNECT, enabled).apply()
    }

    fun loadPlaneState(): MehoPlaneState {
        val raw = prefs.getString(KEY_PLANES, null) ?: return MehoPlaneState()
        return runCatching {
            val obj = JSONObject(raw)
            MehoPlaneState(
                proxyEnabled = obj.optBoolean("proxyEnabled", true),
                tailnetEnabled = obj.optBoolean("tailnetEnabled", true),
                lastActiveProxy = obj.optBoolean("lastActiveProxy", true),
                lastActiveTailnet = obj.optBoolean("lastActiveTailnet", true)
            )
        }.getOrElse { MehoPlaneState() }
    }

    fun savePlaneState(state: MehoPlaneState) {
        val obj = JSONObject()
            .put("proxyEnabled", state.proxyEnabled)
            .put("tailnetEnabled", state.tailnetEnabled)
            .put("lastActiveProxy", state.lastActiveProxy)
            .put("lastActiveTailnet", state.lastActiveTailnet)
        prefs.edit().putString(KEY_PLANES, obj.toString()).commit()
    }

    fun saveWidgetSnapshot(snap: MehoWidgetSnapshot) {
        val obj = JSONObject()
            .put("connected", snap.connected)
            .put("transitioning", snap.transitioning)
            .put("proxyEnabled", snap.proxyEnabled)
            .put("tailnetEnabled", snap.tailnetEnabled)
            .put("splitTunnel", snap.splitTunnel)
            .put("statusText", snap.statusText)
            .put("routingMode", snap.routingMode.rawValue)
            .put("countryCode", snap.countryCode)
            .put("activeProxyName", snap.activeProxyName)
            .put("activeProxyDelayMs", snap.activeProxyDelayMs)
            .put("tailscaleHostname", snap.tailscaleHostname)
            .put("tailscaleDelayMs", snap.tailscaleDelayMs)
            .put("downSpeed", snap.downSpeed)
            .put("upSpeed", snap.upSpeed)
            .put("uptimeSeconds", snap.uptimeSeconds)
            .put("connectionsCount", snap.connectionsCount)
            .put("memoryBytes", snap.memoryBytes)
            .put("memoryLimitBytes", snap.memoryLimitBytes)
        prefs.edit().putString(KEY_WIDGET_SNAPSHOT, obj.toString()).apply()
    }

    fun loadWidgetSnapshot(): MehoWidgetSnapshot {
        val raw = prefs.getString(KEY_WIDGET_SNAPSHOT, null) ?: return MehoWidgetSnapshot()
        return runCatching {
            val obj = JSONObject(raw)
            val conn = obj.optBoolean("connected", false)
            val proxyOn = obj.optBoolean("proxyEnabled", conn)
            val tailnetOn = obj.optBoolean("tailnetEnabled", conn)
            MehoWidgetSnapshot(
                connected = conn,
                transitioning = obj.optBoolean("transitioning", false),
                proxyEnabled = proxyOn,
                tailnetEnabled = tailnetOn,
                splitTunnel = obj.optBoolean("splitTunnel", !proxyOn && tailnetOn),
                statusText = obj.optString("statusText", "Disconnected"),
                routingMode = RoutingMode.fromRaw(obj.optString("routingMode", "rule")),
                countryCode = obj.optString("countryCode", "CN"),
                activeProxyName = obj.optString("activeProxyName", "PROXY"),
                activeProxyDelayMs = obj.optInt("activeProxyDelayMs", 0),
                tailscaleHostname = obj.optString("tailscaleHostname", "android-meho"),
                tailscaleDelayMs = obj.optInt("tailscaleDelayMs", 0),
                downSpeed = obj.optLong("downSpeed", 0),
                upSpeed = obj.optLong("upSpeed", 0),
                uptimeSeconds = obj.optLong("uptimeSeconds", 0),
                connectionsCount = obj.optInt("connectionsCount", 0),
                memoryBytes = obj.optLong("memoryBytes", 0),
                memoryLimitBytes = obj.optLong("memoryLimitBytes", MehoConfig.MEMORY_GAUGE_LIMIT_BYTES)
            )
        }.getOrElse { MehoWidgetSnapshot() }
    }

    private fun setOwnerOnly(file: File) {
        runCatching {
            file.setReadable(false, false)
            file.setReadable(true, true)
            file.setWritable(false, false)
            file.setWritable(true, true)
        }
    }

    companion object {
        private const val KEY_AUTO_RECONNECT = "meho.autoReconnect.v1"
        private const val KEY_PLANES = "meho.planes.v1"
        private const val KEY_WIDGET_SNAPSHOT = "meho.widgetSnapshot.v1"
    }
}
