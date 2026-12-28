import Foundation

extension VPNController {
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

    func publishWidgetSnapshot(forceReload: Bool) {
        let proxyGroup = proxyGroups.first(where: { $0.name == "PROXY" })
        let nodeMap = Dictionary(uniqueKeysWithValues: (proxyGroups + standaloneNodes).map { ($0.name, $0) })
        let rawProxyName = proxyGroup?.now ?? editableVLESSNodes.first?.name ?? "PROXY"
        let activeProxyDelay = nodeMap[rawProxyName]?.delay ?? 0
        let tsName = editableTailscaleNode?.name ?? "TAILSCALE"
        let tsDelay = nodeMap[tsName]?.delay ?? 0

        let snapshot = MehoWidgetSnapshot(
            connected: isConnected,
            proxyEnabled: isConnected && planeState.proxyEnabled,
            tailnetEnabled: isConnected && planeState.tailnetEnabled,
            splitTunnel: isSplitTunnelActive,
            statusText: isConnected ? planeState.connectedTitle : (isTransitioning ? statusLabel : "Standby"),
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
}
