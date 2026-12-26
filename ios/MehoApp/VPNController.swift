import Combine
import Foundation
import NetworkExtension

@MainActor
final class VPNController: ObservableObject {
    @Published var vpnStatus: NEVPNStatus = .disconnected
    @Published var tunnelStatus: TunnelStatus = .idle
    @Published var proxyGroups: [ProxyItem] = []
    @Published var standaloneNodes: [ProxyItem] = []
    @Published var logs: [LogEntry] = []
    @Published var tailscaleAuthURL: String?
    @Published var tailscaleNote: String?

    @Published var configText: String = ""
    @Published var configDirty: Bool = false
    @Published var onDemandEnabled: Bool = false

    @Published var editableVLESSNodes: [EditableVLESSNode] = []
    @Published var editableTailscaleNode: EditableTailscaleNode?
    @Published var ruleSwitches: BuiltinRuleSwitches = BuiltinRuleSwitches()

    @Published var geoIPSize: Int64?
    @Published var geoSiteSize: Int64?
    @Published var isDownloadingGeo: Bool = false
    @Published var isImportingURL: Bool = false
    @Published var testingProxies: Set<String> = []
    @Published var noticeBanner: String?
    @Published var errorBanner: String?

    private var manager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?
    private var pollTimer: Timer?
    private var lastLogID: Int64 = 0
    private var lastWidgetReloadAt: Date = .distantPast

    init() {
        loadLocalConfig()
        refreshGeoSizes()
        errorBanner = MehoPaths.readLastError()
        Task {
            await loadManager()
        }
    }

    deinit {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
        }
        pollTimer?.invalidate()
    }

    var isConnected: Bool { vpnStatus == .connected }
    var isTransitioning: Bool { vpnStatus == .connecting || vpnStatus == .disconnecting || vpnStatus == .reasserting }

    var statusLabel: String {
        switch vpnStatus {
        case .connected: return "Connected"
        case .connecting: return "Connecting"
        case .reasserting: return "Reconnecting"
        case .disconnecting: return "Disconnecting"
        case .disconnected: return "Disconnected"
        case .invalid: return "Not Configured"
        @unknown default: return "Unknown"
        }
    }

    func loadManager() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if let existing = managers.first(where: {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == MehoConstants.tunnelBundleID
            }) ?? managers.first {
                manager = existing
            } else {
                manager = try await createDefaultManager()
            }
            if let manager {
                onDemandEnabled = manager.isOnDemandEnabled
                vpnStatus = manager.connection.status
                observeStatus(of: manager.connection)
                if vpnStatus == .connected {
                    startPolling()
                    await refreshAllLiveState()
                }
            }
        } catch {
            errorBanner = "VPN profile load failed: \(error.localizedDescription)"
        }
    }

    func toggleConnection() async {
        errorBanner = nil
        noticeBanner = nil
        if isConnected || vpnStatus == .connecting {
            disconnect()
            return
        }
        await connect()
    }

    func connect() async {
        do {
            if configDirty || !FileManager.default.fileExists(atPath: MehoPaths.configFileURL.path) {
                try saveConfigToDisk()
            }
            if manager == nil {
                manager = try await createDefaultManager()
            }
            guard let manager else { return }
            try await configureAndSave(manager)
            MehoPaths.saveLastError(nil)
            try manager.connection.startVPNTunnel()
        } catch {
            errorBanner = "Start VPN failed: \(error.localizedDescription)"
        }
    }

    func disconnect() {
        manager?.connection.stopVPNTunnel()
        stopPolling()
    }

    func setOnDemand(_ enabled: Bool) async {
        onDemandEnabled = enabled
        guard let manager else { return }
        do {
            try await configureAndSave(manager)
            noticeBanner = enabled ? "On-Demand enabled" : "On-Demand disabled"
        } catch {
            errorBanner = "Failed to update On-Demand: \(error.localizedDescription)"
        }
    }

    func loadLocalConfig() {
        if let text = try? String(contentsOf: MehoPaths.configFileURL, encoding: .utf8),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            configText = text
        } else {
            configText = MehoQuickConfig.starterTemplateYAML()
            try? saveConfigToDisk()
        }
        configDirty = false
        syncParsedConfigState()
    }

    func syncParsedConfigState() {
        let parsed = MehoYAMLConfigEditor.parseNodes(from: configText)
        editableVLESSNodes = parsed.vless
        editableTailscaleNode = parsed.tailscale
        ruleSwitches = MehoYAMLConfigEditor.detectSwitches(from: configText)
        publishWidgetSnapshot(forceReload: false)
    }

    func saveConfigToDisk() throws {
        let trimmed = configText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "Meho", code: 2, userInfo: [NSLocalizedDescriptionKey: "Config YAML is empty"])
        }
        try FileManager.default.createDirectory(at: MehoPaths.homeDirURL, withIntermediateDirectories: true)
        try (configText + (configText.hasSuffix("\n") ? "" : "\n"))
            .write(to: MehoPaths.configFileURL, atomically: true, encoding: .utf8)
        configDirty = false
        syncParsedConfigState()
    }

    func saveAndReload() async {
        errorBanner = nil
        noticeBanner = nil
        do {
            try saveConfigToDisk()
            if isConnected {
                let data = try await sendIPC(.reload)
                let resp = try JSONDecoder().decode(BasicResponse.self, from: data)
                if resp.ok {
                    noticeBanner = "Saved and reloaded live core"
                    await refreshAllLiveState()
                } else {
                    errorBanner = resp.error ?? "Reload failed"
                }
            } else {
                noticeBanner = "Configuration saved"
            }
        } catch {
            errorBanner = "Save failed: \(error.localizedDescription)"
        }
    }

    func saveVLESSNode(_ node: EditableVLESSNode) async {
        configText = MehoYAMLConfigEditor.upsertVLESS(node, in: configText)
        configDirty = true
        await saveAndReload()
    }

    func deleteVLESSNode(named name: String) async {
        configText = MehoYAMLConfigEditor.deleteProxy(named: name, in: configText)
        configDirty = true
        await saveAndReload()
    }

    func saveTailscaleNode(_ node: EditableTailscaleNode) async {
        configText = MehoYAMLConfigEditor.upsertTailscale(node, in: configText)
        configDirty = true
        await saveAndReload()
    }

    func applyRuleSwitches(_ next: BuiltinRuleSwitches) async {
        ruleSwitches = next
        configText = MehoYAMLConfigEditor.applyRuleSwitches(next, in: configText)
        configDirty = true
        await saveAndReload()
    }

    func importConfigFromURL(_ urlString: String) async {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            errorBanner = "Enter a valid http:// or https:// subscription URL"
            return
        }
        isImportingURL = true
        defer { isImportingURL = false }
        errorBanner = nil
        noticeBanner = nil
        do {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.setValue("Meho/\(MehoConstants.appVersion)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw NSError(domain: "Meho", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
            }
            guard let text = String(data: data, encoding: .utf8), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw NSError(domain: "Meho", code: 3, userInfo: [NSLocalizedDescriptionKey: "Response was empty or non-UTF8"])
            }
            configText = text
            configDirty = true
            await saveAndReload()
        } catch {
            errorBanner = "Import failed: \(error.localizedDescription)"
        }
    }

    func setMode(_ mode: RoutingMode) async {
        guard isConnected else { return }
        do {
            let data = try await sendIPC(.setMode(mode))
            let resp = try JSONDecoder().decode(BasicResponse.self, from: data)
            if resp.ok {
                await pollStatus()
                publishWidgetSnapshot(forceReload: true)
            } else {
                errorBanner = resp.error ?? "Failed to switch mode"
            }
        } catch {
            errorBanner = "Switch mode failed: \(error.localizedDescription)"
        }
    }

    func selectProxy(group: String, proxy: String) async {
        guard isConnected else { return }
        do {
            let data = try await sendIPC(.select(group: group, proxy: proxy))
            let resp = try JSONDecoder().decode(BasicResponse.self, from: data)
            if resp.ok {
                await fetchProxies()
            } else {
                errorBanner = resp.error ?? "Select failed"
            }
        } catch {
            errorBanner = "Select proxy failed: \(error.localizedDescription)"
        }
    }

    func testDelay(proxy: String) async {
        guard isConnected else { return }
        testingProxies.insert(proxy)
        defer { testingProxies.remove(proxy) }
        do {
            _ = try await sendIPC(.delay(proxy: proxy))
            await fetchProxies()
        } catch {
            errorBanner = "Delay test failed for \(proxy): \(error.localizedDescription)"
        }
    }

    func testGroupDelays(_ group: ProxyItem) async {
        guard isConnected, let members = group.all else { return }
        await withTaskGroup(of: Void.self) { taskGroup in
            for member in members where member != "DIRECT" && member != "REJECT" {
                taskGroup.addTask { [weak self] in
                    await self?.testDelay(proxy: member)
                }
            }
        }
    }

    func testAllNodes() async {
        guard isConnected else { return }
        let targets = (editableVLESSNodes.map(\.name) + (editableTailscaleNode.map { [$0.name] } ?? []))
        await withTaskGroup(of: Void.self) { taskGroup in
            for name in Set(targets) {
                taskGroup.addTask { [weak self] in
                    await self?.testDelay(proxy: name)
                }
            }
        }
    }

    func triggerGC() async {
        guard isConnected else { return }
        do {
            _ = try await sendIPC(.gc)
            await pollStatus()
            noticeBanner = "Triggered Go GC + FreeOSMemory"
        } catch {
            errorBanner = "GC request failed: \(error.localizedDescription)"
        }
    }

    func refreshAllLiveState() async {
        await pollStatus()
        await fetchProxies()
        await fetchLogs(reset: true)
    }

    func pollStatus() async {
        guard isConnected else { return }
        do {
            let data = try await sendIPC(.status)
            let decoded = try JSONDecoder().decode(TunnelStatus.self, from: data)
            tunnelStatus = decoded
            if let auth = decoded.tailscaleAuthUrl, !auth.isEmpty { tailscaleAuthURL = auth }
            if let note = decoded.tailscaleNote, !note.isEmpty { tailscaleNote = note }
            publishWidgetSnapshot(forceReload: false)
        } catch { }
    }

    func fetchProxies() async {
        guard isConnected else { return }
        do {
            let data = try await sendIPC(.proxies)
            let decoded = try JSONDecoder().decode(ProxiesResponse.self, from: data)
            if decoded.ok {
                proxyGroups = decoded.groups ?? []
                standaloneNodes = decoded.nodes ?? []
                publishWidgetSnapshot(forceReload: true)
            }
        } catch {
            errorBanner = "Load proxies failed: \(error.localizedDescription)"
        }
    }

    func fetchLogs(reset: Bool = false) async {
        guard isConnected else { return }
        if reset { lastLogID = 0 }
        do {
            let data = try await sendIPC(.logs(sinceId: lastLogID, limit: 250))
            let decoded = try JSONDecoder().decode(LogsResponse.self, from: data)
            if decoded.ok {
                let incoming = decoded.entries ?? []
                if reset {
                    logs = incoming
                } else if !incoming.isEmpty {
                    logs.append(contentsOf: incoming)
                    if logs.count > 400 { logs.removeFirst(logs.count - 400) }
                }
                if let maxID = logs.last?.id { lastLogID = maxID }
                tailscaleAuthURL = decoded.tailscaleAuthUrl?.isEmpty == false ? decoded.tailscaleAuthUrl : nil
                tailscaleNote = decoded.tailscaleNote?.isEmpty == false ? decoded.tailscaleNote : nil
            }
        } catch { }
    }

    func clearLogs() async {
        logs = []
        lastLogID = 0
        guard isConnected else { return }
        _ = try? await sendIPC(.clearLogs)
    }

    func resetTailscaleState() {
        do {
            try MehoPaths.resetTailscaleState()
            tailscaleAuthURL = nil
            tailscaleNote = "State cleared (reconnect to re-register)"
            noticeBanner = "Tailscale state directory cleared"
        } catch {
            errorBanner = "Reset failed: \(error.localizedDescription)"
        }
    }

    func refreshGeoSizes() {
        geoIPSize = MehoPaths.fileSize(at: MehoPaths.geoIPFileURL)
        geoSiteSize = MehoPaths.fileSize(at: MehoPaths.geoSiteFileURL)
    }

    func downloadGeoDatabases() async {
        isDownloadingGeo = true
        defer { isDownloadingGeo = false }
        errorBanner = nil
        noticeBanner = nil

        let files: [(URL, URL)] = [
            (URL(string: "https://github.com/MetaCubeX/meta-rules-dat/releases/latest/download/geoip.metadb")!, MehoPaths.geoIPFileURL),
            (URL(string: "https://github.com/MetaCubeX/meta-rules-dat/releases/latest/download/geosite.dat")!, MehoPaths.geoSiteFileURL),
        ]

        do {
            try FileManager.default.createDirectory(at: MehoPaths.homeDirURL, withIntermediateDirectories: true)
            for (remote, local) in files {
                var req = URLRequest(url: remote, timeoutInterval: 60)
                req.setValue("Meho/\(MehoConstants.appVersion)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    throw NSError(domain: "Meho", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Download \(local.lastPathComponent) failed (HTTP \(http.statusCode))"])
                }
                try data.write(to: local, options: .atomic)
            }
            refreshGeoSizes()
            noticeBanner = "Updated geoip.metadb and geosite.dat in App Group"
        } catch {
            errorBanner = "GeoData download failed: \(error.localizedDescription)"
        }
    }

    private func createDefaultManager() async throws -> NETunnelProviderManager {
        let mgr = NETunnelProviderManager()
        try await configureAndSave(mgr)
        return mgr
    }

    private func configureAndSave(_ mgr: NETunnelProviderManager) async throws {
        let proto = (mgr.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
        proto.providerBundleIdentifier = MehoConstants.tunnelBundleID
        proto.serverAddress = "Meho Local Tunnel"
        proto.includeAllNetworks = false
        mgr.protocolConfiguration = proto
        mgr.localizedDescription = "Meho"
        mgr.isEnabled = true
        mgr.isOnDemandEnabled = onDemandEnabled
        mgr.onDemandRules = onDemandEnabled ? [NEOnDemandRuleConnect()] : []
        try await mgr.saveToPreferences()
        try await mgr.loadFromPreferences()
    }

    private func observeStatus(of connection: NEVPNConnection) {
        if let statusObserver { NotificationCenter.default.removeObserver(statusObserver) }
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: connection,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.vpnStatus = connection.status
                if connection.status == .connected {
                    self.errorBanner = nil
                    self.startPolling()
                    await self.refreshAllLiveState()
                    await self.testAllNodes()
                    self.publishWidgetSnapshot(forceReload: true)
                } else if connection.status == .disconnected {
                    self.stopPolling()
                    self.tunnelStatus = .idle
                    if let savedErr = MehoPaths.readLastError() { self.errorBanner = savedErr }
                    self.publishWidgetSnapshot(forceReload: true)
                } else {
                    self.publishWidgetSnapshot(forceReload: true)
                }
            }
        }
    }

    private func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isConnected else { return }
                await self.pollStatus()
                await self.fetchLogs(reset: false)
            }
        }
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func publishWidgetSnapshot(forceReload: Bool) {
        let proxyGroup = proxyGroups.first(where: { $0.name == "PROXY" })
        let nodeMap = Dictionary(uniqueKeysWithValues: (proxyGroups + standaloneNodes).map { ($0.name, $0) })
        let rawProxyName = proxyGroup?.now ?? editableVLESSNodes.first?.name ?? "PROXY"
        let activeProxyDelay = nodeMap[rawProxyName]?.delay ?? 0
        let tsName = editableTailscaleNode?.name ?? "TAILSCALE"
        let tsDelay = nodeMap[tsName]?.delay ?? 0

        let snapshot = MehoWidgetSnapshot(
            connected: isConnected,
            statusText: isConnected ? "Connected" : (isTransitioning ? statusLabel : "Standby"),
            routingMode: tunnelStatus.routingMode,
            countryLabel: ruleSwitches.countryMode.shortLabel,
            activeProxyName: MehoRedactor.redactText(rawProxyName),
            activeProxyDelayMs: (activeProxyDelay > 0 && activeProxyDelay < 65535) ? activeProxyDelay : 0,
            tailscaleHostname: editableTailscaleNode?.hostname ?? "tailnet",
            tailscaleDelayMs: (tsDelay > 0 && tsDelay < 65535) ? tsDelay : 0,
            downSpeed: isConnected ? tunnelStatus.downSpeed : 0,
            upSpeed: isConnected ? tunnelStatus.upSpeed : 0,
            downTotal: tunnelStatus.downTotal,
            upTotal: tunnelStatus.upTotal,
            connectionsCount: isConnected ? tunnelStatus.connectionsCount : 0,
            uptimeSeconds: isConnected ? tunnelStatus.uptimeSeconds : 0,
            physFootprintBytes: isConnected ? (tunnelStatus.physFootprintBytes ?? 0) : 0,
            memoryLimitBytes: tunnelStatus.memoryLimitBytes ?? MehoConstants.memoryHardLimitBytes,
            updatedAt: Date()
        )
        MehoWidgetSnapshotStore.save(snapshot)

        let now = Date()
        if forceReload || now.timeIntervalSince(lastWidgetReloadAt) >= 15 {
            lastWidgetReloadAt = now
            MehoWidgetSnapshotStore.reloadAllWidgets()
        }
    }

    private func sendIPC(_ request: MehoIPCRequest) async throws -> Data {
        guard let session = manager?.connection as? NETunnelProviderSession else {
            throw NSError(domain: "Meho", code: 4, userInfo: [NSLocalizedDescriptionKey: "Tunnel session unavailable"])
        }
        let payload = try request.encoded()
        return try await withCheckedThrowingContinuation { continuation in
            do {
                try session.sendProviderMessage(payload) { response in
                    if let response {
                        continuation.resume(returning: response)
                    } else {
                        continuation.resume(throwing: NSError(domain: "Meho", code: 5, userInfo: [NSLocalizedDescriptionKey: "Empty IPC response"]))
                    }
                }
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
