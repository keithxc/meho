package com.keithxc.meho.core

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.keithxc.meho.system.MehoTileService
import com.keithxc.meho.system.MehoWidgetProvider
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors

class MehoController private constructor(context: Context) {
    private val appContext = context.applicationContext
    val storage = MehoStorage(appContext)
    val privacy = MehoPrivacyStore.create(appContext)

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newCachedThreadPool()
    private val listeners = CopyOnWriteArrayList<() -> Unit>()

    var vpnState: MehoVpnService.State = MehoVpnService.currentState
        private set
    var planeState: MehoPlaneState = storage.loadPlaneState()
        private set
    var autoReconnect: Boolean = storage.loadAutoReconnect()
        private set
    var tunnelStatus: TunnelStatus = TunnelStatus.IDLE
        private set
    var proxyGroups: List<ProxyItem> = emptyList()
        private set
    var standaloneNodes: List<ProxyItem> = emptyList()
        private set
    var testingProxies: Set<String> = emptySet()
        private set
    var logs: List<LogEntry> = emptyList()
        private set
    var tailscaleAuthURL: String? = null
        private set
    var tailscaleNote: String? = null
        private set
    var configText: String = ""
        private set
    var configDirty: Boolean = false
        private set
    var editableVLESSNodes: List<EditableVLESSNode> = emptyList()
        private set
    var editableTailscaleNode: EditableTailscaleNode? = null
        private set
    var ruleSwitches: BuiltinRuleSwitches = BuiltinRuleSwitches()
        private set
    var geoIPSize: Long? = null
        private set
    var geoSiteSize: Long? = null
        private set
    var isDownloadingGeo: Boolean = false
        private set
    var isImportingURL: Boolean = false
        private set
    var errorBanner: String? = null
    var noticeBanner: String? = null

    private var lastLogId: Long = 0
    private var pollingActive = false

    val isConnected: Boolean
        get() = vpnState == MehoVpnService.State.CONNECTED

    val isProxyActive: Boolean
        get() = (isConnected || vpnState == MehoVpnService.State.CONNECTING) && planeState.proxyEnabled

    val isTailnetActive: Boolean
        get() = (isConnected || vpnState == MehoVpnService.State.CONNECTING) && planeState.tailnetEnabled

    val isSplitTunnelActive: Boolean
        get() = isConnected && !planeState.proxyEnabled && planeState.tailnetEnabled

    val isTransitioning: Boolean
        get() = vpnState == MehoVpnService.State.CONNECTING || vpnState == MehoVpnService.State.DISCONNECTING

    val statusLabel: String
        get() = when (vpnState) {
            MehoVpnService.State.CONNECTED -> planeState.connectedTitle
            MehoVpnService.State.CONNECTING -> "Connecting…"
            MehoVpnService.State.DISCONNECTING -> "Disconnecting…"
            MehoVpnService.State.DISCONNECTED -> "Disconnected"
        }

    private val pollRunnable = object : Runnable {
        override fun run() {
            if (!pollingActive) return
            vpnState = MehoVpnService.currentState
            if (isConnected) {
                pollLiveTick()
            } else if (tunnelStatus.running) {
                tunnelStatus = TunnelStatus.IDLE
                notifyUI()
            }
            mainHandler.postDelayed(this, 1000L)
        }
    }

    init {
        reloadConfigFromDisk()
        privacy.addListener { notifyUI() }
    }

    fun addListener(listener: () -> Unit) {
        listeners.add(listener)
    }

    fun removeListener(listener: () -> Unit) {
        listeners.remove(listener)
    }

    fun notifyUI() {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            listeners.forEach { it() }
        } else {
            mainHandler.post { listeners.forEach { it() } }
        }
    }

    fun startPolling() {
        if (pollingActive) return
        pollingActive = true
        vpnState = MehoVpnService.currentState
        if (isConnected) refreshAllLiveState()
        mainHandler.post(pollRunnable)
    }

    fun stopPolling() {
        pollingActive = false
        mainHandler.removeCallbacks(pollRunnable)
        persistWidgetSnapshot()
    }

    fun reloadConfigFromDisk() {
        configText = storage.loadConfig()
        configDirty = false
        geoIPSize = storage.geoIPSizeBytes()
        geoSiteSize = storage.geoSiteSizeBytes()
        planeState = storage.loadPlaneState()
        syncParsedConfigState()
        persistWidgetSnapshot()
        notifyUI()
    }

    fun updateDraftConfig(text: String) {
        configText = text
        configDirty = true
        notifyUI()
    }

    fun syncParsedConfigState() {
        val parsed = MehoYAMLConfigEditor.parseNodes(configText)
        editableVLESSNodes = parsed.vless
        editableTailscaleNode = parsed.tailscale
        ruleSwitches = MehoYAMLConfigEditor.detectSwitches(configText)
    }

    fun setAutoReconnect(enabled: Boolean) {
        autoReconnect = enabled
        storage.saveAutoReconnect(enabled)
        noticeBanner = if (enabled) "Auto reconnect enabled" else "Auto reconnect disabled"
        notifyUI()
    }

    fun setPlaneState(proxy: Boolean, tailnet: Boolean) {
        planeState = planeState.withPlanes(proxy, tailnet)
        storage.savePlaneState(planeState)
        persistWidgetSnapshot()
        notifyUI()
    }

    fun restoreLastActivePlanesIfNeeded() {
        if (!planeState.isAnyEnabled) {
            planeState = planeState.restoredLastActive()
            storage.savePlaneState(planeState)
        }
    }

    fun startVpnService() {
        errorBanner = null
        restoreLastActivePlanesIfNeeded()
        vpnState = MehoVpnService.State.CONNECTING
        notifyUI()
        MehoVpnService.startService(appContext)
    }

    fun reloadRunningPlanes() {
        if (!isConnected) return
        errorBanner = null
        MehoVpnService.reloadService(appContext)
        notifyUI()
    }

    fun stopVpnService() {
        vpnState = MehoVpnService.State.DISCONNECTING
        notifyUI()
        MehoVpnService.stopService(appContext)
    }

    fun onServiceStateChanged(state: MehoVpnService.State) {
        mainHandler.post {
            vpnState = state
            if (state == MehoVpnService.State.CONNECTED) {
                errorBanner = null
                refreshAllLiveState()
                mainHandler.postDelayed({ testAllNodes() }, 1800L)
            } else if (state == MehoVpnService.State.DISCONNECTED) {
                tunnelStatus = TunnelStatus.IDLE
                proxyGroups = emptyList()
                standaloneNodes = emptyList()
                testingProxies = emptySet()
            }
            persistWidgetSnapshot()
            MehoTileService.requestTileSync(appContext)
            MehoWidgetProvider.requestWidgetUpdate(appContext)
            notifyUI()
        }
    }

    fun onServiceError(message: String) {
        mainHandler.post {
            vpnState = MehoVpnService.State.DISCONNECTED
            errorBanner = message
            tunnelStatus = TunnelStatus.IDLE
            persistWidgetSnapshot()
            notifyUI()
        }
    }

    fun refreshAllLiveState() {
        if (!isConnected) return
        ioExecutor.execute {
            runCatching {
                MehoCoreBridge.ensureLoaded()
                val statusRaw = MehoCoreBridge.nativeHandleIpc("""{"action":"status"}""")
                val proxiesRaw = MehoCoreBridge.nativeHandleIpc("""{"action":"proxies"}""")
                val logsRaw = MehoCoreBridge.nativeHandleIpc(
                    JSONObject().put("action", "logs").put("sinceId", lastLogId).put("limit", 200).toString()
                )
                val status = TunnelStatus.fromJson(statusRaw)
                val proxies = ProxiesResponse.fromJson(proxiesRaw)
                val logsResp = LogsResponse.fromJson(logsRaw)
                mainHandler.post {
                    if (status.ok) {
                        tunnelStatus = status
                        if (status.running && (status.proxyEnabled || status.tailnetEnabled)) {
                            planeState = planeState.withPlanes(status.proxyEnabled, status.tailnetEnabled)
                        }
                        tailscaleAuthURL = status.tailscaleAuthUrl
                        tailscaleNote = status.tailscaleNote
                    }
                    if (proxies.ok) {
                        proxyGroups = proxies.groups
                        standaloneNodes = proxies.nodes
                    }
                    applyLogsResponse(logsResp)
                    persistWidgetSnapshot()
                    MehoWidgetProvider.requestWidgetUpdate(appContext)
                    notifyUI()
                }
            }
        }
    }

    private fun pollLiveTick() {
        ioExecutor.execute {
            runCatching {
                MehoCoreBridge.ensureLoaded()
                val statusRaw = MehoCoreBridge.nativeHandleIpc("""{"action":"status"}""")
                val logsRaw = MehoCoreBridge.nativeHandleIpc(
                    JSONObject().put("action", "logs").put("sinceId", lastLogId).put("limit", 120).toString()
                )
                val status = TunnelStatus.fromJson(statusRaw)
                val logsResp = LogsResponse.fromJson(logsRaw)
                mainHandler.post {
                    if (status.ok) {
                        tunnelStatus = status
                        if (status.running && (status.proxyEnabled || status.tailnetEnabled)) {
                            planeState = planeState.withPlanes(status.proxyEnabled, status.tailnetEnabled)
                        }
                        tailscaleAuthURL = status.tailscaleAuthUrl
                        tailscaleNote = status.tailscaleNote
                    }
                    applyLogsResponse(logsResp)
                    notifyUI()
                }
            }
        }
    }

    private fun applyLogsResponse(resp: LogsResponse) {
        if (!resp.ok) return
        if (resp.entries.isNotEmpty()) {
            lastLogId = maxOf(lastLogId, resp.entries.last().id)
            val combined = (logs + resp.entries)
            logs = if (combined.size > 400) combined.takeLast(400) else combined
        }
        if (resp.tailscaleAuthUrl != null) tailscaleAuthURL = resp.tailscaleAuthUrl
        if (resp.tailscaleNote != null) tailscaleNote = resp.tailscaleNote
    }

    fun setMode(mode: RoutingMode) {
        if (!isProxyActive) return
        ioExecutor.execute {
            runCatching {
                MehoCoreBridge.ensureLoaded()
                val req = JSONObject().put("action", "mode").put("mode", mode.rawValue).toString()
                MehoCoreBridge.nativeHandleIpc(req)
                refreshAllLiveState()
            }
        }
    }

    fun selectProxy(group: String, proxy: String) {
        if (!isConnected) return
        ioExecutor.execute {
            runCatching {
                MehoCoreBridge.ensureLoaded()
                val req = JSONObject()
                    .put("action", "select")
                    .put("group", group)
                    .put("proxy", proxy)
                    .toString()
                MehoCoreBridge.nativeHandleIpc(req)
                refreshAllLiveState()
            }
        }
    }

    fun testDelay(proxyName: String) {
        if (!isConnected) return
        mainHandler.post {
            testingProxies = testingProxies + proxyName
            notifyUI()
        }
        ioExecutor.execute {
            try {
                MehoCoreBridge.ensureLoaded()
                val req = JSONObject()
                    .put("action", "delay")
                    .put("proxy", proxyName)
                    .put("url", MehoConfig.DEFAULT_DELAY_TEST_URL)
                    .put("timeout", 5000)
                    .toString()
                MehoCoreBridge.nativeHandleIpc(req)
            } finally {
                mainHandler.post {
                    testingProxies = testingProxies - proxyName
                    refreshAllLiveState()
                }
            }
        }
    }

    fun testGroupDelays(group: ProxyItem) {
        group.all.filter { !it.equals("DIRECT", ignoreCase = true) && !it.equals("REJECT", ignoreCase = true) }
            .forEach { testDelay(it) }
    }

    fun testAllNodes() {
        if (!isConnected) return
        if (isProxyActive) editableVLESSNodes.forEach { testDelay(it.name) }
        if (isTailnetActive) editableTailscaleNode?.let { testDelay(it.name) }
    }

    fun triggerGC() {
        if (!isConnected) return
        ioExecutor.execute {
            runCatching {
                MehoCoreBridge.ensureLoaded()
                MehoCoreBridge.nativeHandleIpc("""{"action":"gc"}""")
                refreshAllLiveState()
            }
        }
    }

    fun clearLogs() {
        logs = emptyList()
        lastLogId = 0
        notifyUI()
        if (isConnected) {
            ioExecutor.execute {
                runCatching { MehoCoreBridge.nativeHandleIpc("""{"action":"clear_logs"}""") }
            }
        }
    }

    fun saveAndReload(notice: String? = null) {
        storage.saveConfig(configText)
        configDirty = false
        syncParsedConfigState()
        if (isConnected) {
            MehoVpnService.reloadService(appContext)
            noticeBanner = notice ?: "Saved and hot-reloaded config"
        } else {
            noticeBanner = notice ?: "Saved config.yaml"
        }
        persistWidgetSnapshot()
        notifyUI()
    }

    fun saveVLESSNode(node: EditableVLESSNode) {
        configText = MehoYAMLConfigEditor.upsertVLESS(node, configText)
        saveAndReload("Saved VLESS node ${node.name}")
    }

    fun deleteVLESSNode(name: String) {
        configText = MehoYAMLConfigEditor.deleteProxy(name, configText)
        saveAndReload("Deleted VLESS node $name")
    }

    fun saveTailscaleNode(node: EditableTailscaleNode) {
        configText = MehoYAMLConfigEditor.upsertTailscale(node, configText)
        saveAndReload("Updated Tailscale (${node.hostname})")
    }

    fun resetTailscaleState() {
        storage.clearTailscaleState()
        noticeBanner = "Cleared saved Tailscale identity state"
        if (isConnected) MehoVpnService.reloadService(appContext)
        notifyUI()
    }

    fun applyRuleSwitches(next: BuiltinRuleSwitches) {
        ruleSwitches = next
        configText = MehoYAMLConfigEditor.applyRuleSwitches(next, configText)
        saveAndReload("Updated routing rules (${next.countryMode.shortLabel})")
    }

    fun downloadGeoDatabases() {
        if (isDownloadingGeo) return
        isDownloadingGeo = true
        errorBanner = null
        notifyUI()
        ioExecutor.execute {
            try {
                downloadToFile(MehoConfig.GEOIP_URL, storage.geoIPFile)
                downloadToFile(MehoConfig.GEOSITE_URL, storage.geoSiteFile)
                mainHandler.post {
                    isDownloadingGeo = false
                    geoIPSize = storage.geoIPSizeBytes()
                    geoSiteSize = storage.geoSiteSizeBytes()
                    noticeBanner = "Updated geoip.metadb and geosite.dat"
                    if (isConnected) MehoVpnService.reloadService(appContext)
                    notifyUI()
                }
            } catch (e: Exception) {
                mainHandler.post {
                    isDownloadingGeo = false
                    errorBanner = "GeoDB download failed: ${e.message}"
                    notifyUI()
                }
            }
        }
    }

    fun importConfigFromURL(rawUrl: String) {
        val trimmed = rawUrl.trim()
        if (trimmed.isEmpty() || isImportingURL) return
        isImportingURL = true
        errorBanner = null
        notifyUI()
        ioExecutor.execute {
            try {
                val conn = URL(trimmed).openConnection() as HttpURLConnection
                conn.connectTimeout = 15_000
                conn.readTimeout = 20_000
                conn.instanceFollowRedirects = true
                val code = conn.responseCode
                if (code !in 200..299) throw IllegalStateException("HTTP $code")
                val body = conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                conn.disconnect()
                mainHandler.post {
                    isImportingURL = false
                    configText = body
                    configDirty = true
                    syncParsedConfigState()
                    noticeBanner = "Fetched config — tap Save to apply"
                    notifyUI()
                }
            } catch (e: Exception) {
                mainHandler.post {
                    isImportingURL = false
                    errorBanner = "URL fetch failed: ${e.message}"
                    notifyUI()
                }
            }
        }
    }

    private fun downloadToFile(urlStr: String, dest: File) {
        val conn = URL(urlStr).openConnection() as HttpURLConnection
        conn.connectTimeout = 20_000
        conn.readTimeout = 60_000
        conn.instanceFollowRedirects = true
        val code = conn.responseCode
        if (code !in 200..299) {
            conn.disconnect()
            throw IllegalStateException("HTTP $code")
        }
        val tmp = File(dest.parentFile, "${dest.name}.tmp")
        conn.inputStream.use { input ->
            tmp.outputStream().use { output -> input.copyTo(output) }
        }
        conn.disconnect()
        if (!tmp.renameTo(dest)) {
            tmp.copyTo(dest, overwrite = true)
            tmp.delete()
        }
    }

    private fun persistWidgetSnapshot() {
        val liveMap = (proxyGroups + standaloneNodes).associateBy { it.name }
        val proxyGroup = proxyGroups.firstOrNull { it.name == "PROXY" }
        val activeProxy = proxyGroup?.now ?: editableVLESSNodes.firstOrNull()?.name ?: "PROXY"
        val tsName = editableTailscaleNode?.name ?: "TAILSCALE"
        val snap = MehoWidgetSnapshot(
            connected = isConnected,
            transitioning = isTransitioning,
            proxyEnabled = isConnected && planeState.proxyEnabled,
            tailnetEnabled = isConnected && planeState.tailnetEnabled,
            splitTunnel = isSplitTunnelActive,
            statusText = statusLabel,
            routingMode = tunnelStatus.routingMode,
            countryCode = ruleSwitches.countryMode.rawValue.uppercase(),
            activeProxyName = MehoRedactor.redactText(activeProxy),
            activeProxyDelayMs = liveMap[activeProxy]?.delay ?: 0,
            tailscaleHostname = editableTailscaleNode?.hostname ?: "android-meho",
            tailscaleDelayMs = liveMap[tsName]?.delay ?: 0,
            downSpeed = tunnelStatus.downSpeed,
            upSpeed = tunnelStatus.upSpeed,
            uptimeSeconds = tunnelStatus.uptimeSeconds,
            connectionsCount = tunnelStatus.connectionsCount,
            memoryBytes = tunnelStatus.goMemoryBytes,
            memoryLimitBytes = MehoConfig.MEMORY_GAUGE_LIMIT_BYTES
        )
        storage.saveWidgetSnapshot(snap)
    }

    companion object {
        @Volatile
        private var instance: MehoController? = null

        fun getInstance(context: Context): MehoController =
            instance ?: synchronized(this) {
                instance ?: MehoController(context.applicationContext).also { instance = it }
            }
    }
}
