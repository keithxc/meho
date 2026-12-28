import Darwin
import Foundation
import Network
import NetworkExtension
import OSLog

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let logger = Logger(subsystem: "meho.tunnel", category: "PacketTunnel")
    private var pathMonitor: NWPathMonitor?
    private let monitorQueue = DispatchQueue(label: "meho.tunnel.path-monitor")
    private var lastInterfaceSignature: String?
    private var widgetTimer: DispatchSourceTimer?
    private var currentSplitTunnel: Bool = false
    private var currentTailnetDomains: [String] = []

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let configURL = MehoPaths.configFileURL
        guard let yamlText = try? String(contentsOf: configURL, encoding: .utf8),
              !yamlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let err = tunnelError("Missing config.yaml in App Group. Open Meho and save a configuration first.")
            MehoPaths.saveLastError(err.localizedDescription)
            completionHandler(err)
            return
        }

        var planes = MehoPlaneStore.load()
        if !planes.isAnyEnabled {
            planes.restoreLastActive()
            MehoPlaneStore.save(planes)
        }

        guard let tunInfo = extractTunSettings(yamlText: yamlText, planes: planes), tunInfo.ok else {
            let msg = extractTunSettings(yamlText: yamlText, planes: planes)?.error ?? "Invalid YAML configuration"
            let err = tunnelError(msg)
            MehoPaths.saveLastError(msg)
            completionHandler(err)
            return
        }

        let networkSettings = buildNetworkSettings(from: tunInfo)
        setTunnelNetworkSettings(networkSettings) { [weak self] settingsError in
            guard let self else { return }
            if let settingsError {
                MehoPaths.saveLastError("setTunnelNetworkSettings failed: \(settingsError.localizedDescription)")
                completionHandler(settingsError)
                return
            }

            guard let dupFD = UtunFD.duplicate(from: self.packetFlow) else {
                let err = self.tunnelError("Failed to locate NEPacketTunnelFlow utun file descriptor")
                MehoPaths.saveLastError(err.localizedDescription)
                completionHandler(err)
                return
            }

            let mtu = Int32(tunInfo.mtu ?? 1500)
            let homeDir = MehoPaths.homeDirURL.path
            let proxyFlag: Int32 = planes.proxyEnabled ? 1 : 0
            let tailnetFlag: Int32 = planes.tailnetEnabled ? 1 : 0
            let startResult = self.callCoreString {
                homeDir.withCString { homePtr in
                    yamlText.withCString { yamlPtr in
                        meho_start_ex(homePtr, yamlPtr, dupFD, mtu, MehoConstants.goMemoryBudgetBytes, proxyFlag, tailnetFlag)
                    }
                }
            }

            if let data = startResult.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(BasicResponse.self, from: data),
               parsed.ok {
                self.currentSplitTunnel = tunInfo.splitTunnel ?? planes.isSplitTunnel
                self.currentTailnetDomains = tunInfo.tailnetDomains ?? ["ts.net"]
                MehoPaths.saveLastError(nil)
                self.startPathMonitor()
                self.startWidgetSnapshotTimer()
                self.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: true)
                self.logger.info("Meho tunnel started (fd=\(dupFD), mtu=\(mtu), proxy=\(planes.proxyEnabled), tailnet=\(planes.tailnetEnabled), split=\(self.currentSplitTunnel))")
                completionHandler(nil)
            } else {
                Darwin.close(dupFD)
                let parsedErr = startResult.data(using: .utf8)
                    .flatMap { try? JSONDecoder().decode(BasicResponse.self, from: $0) }?.error
                let msg = parsedErr ?? "Mihomo core failed to start"
                MehoPaths.saveLastError(msg)
                self.logger.error("Meho tunnel failed: \(msg, privacy: .public)")
                completionHandler(self.tunnelError(msg))
            }
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        logger.info("Stopping Meho tunnel (reason=\(reason.rawValue))")
        stopWidgetSnapshotTimer()
        stopPathMonitor()
        meho_stop()
        publishTunnelWidgetSnapshot(connected: false, reloadWidgets: true)
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        guard let completionHandler else { return }
        guard let request = try? JSONDecoder().decode(MehoIPCRequest.self, from: messageData) else {
            completionHandler(Data(#"{"ok":false,"error":"invalid ipc payload"}"#.utf8))
            return
        }

        if request.action == "reload" {
            handleReloadMessageAsync(completionHandler: completionHandler)
            return
        }

        guard let reqString = String(data: messageData, encoding: .utf8) else {
            completionHandler(Data(#"{"ok":false,"error":"non-utf8 ipc payload"}"#.utf8))
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else {
                completionHandler(nil)
                return
            }
            var reply = self.callCoreString {
                reqString.withCString { meho_handle_ipc($0) }
            }
            if request.action == "status" {
                reply = self.enrichStatusWithFootprint(reply)
            } else if request.action == "mode" || request.action == "select" {
                self.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: true)
            }
            completionHandler(Data(reply.utf8))
        }
    }

    private func handleReloadMessageAsync(completionHandler: @escaping (Data?) -> Void) {
        guard let yamlText = try? String(contentsOf: MehoPaths.configFileURL, encoding: .utf8),
              !yamlText.isEmpty else {
            completionHandler(Data(#"{"ok":false,"error":"config.yaml is missing or empty"}"#.utf8))
            return
        }
        let planes = MehoPlaneStore.load()
        guard planes.isAnyEnabled else {
            completionHandler(Data(#"{"ok":false,"error":"both planes disabled; stop tunnel instead"}"#.utf8))
            return
        }
        guard let tunInfo = extractTunSettings(yamlText: yamlText, planes: planes), tunInfo.ok else {
            let msg = extractTunSettings(yamlText: yamlText, planes: planes)?.error ?? "Invalid configuration"
            let escaped = msg.replacingOccurrences(of: "\"", with: "\\\"")
            completionHandler(Data("{\"ok\":false,\"error\":\"\(escaped)\"}".utf8))
            return
        }

        let nextSplit = tunInfo.splitTunnel ?? planes.isSplitTunnel
        let nextDomains = tunInfo.tailnetDomains ?? ["ts.net"]
        let needsRouteReapply = (nextSplit != currentSplitTunnel)
            || (nextSplit && nextDomains != currentTailnetDomains)

        let applyReload = { [weak self] in
            guard let self else {
                completionHandler(nil)
                return
            }
            let proxyFlag: Int32 = planes.proxyEnabled ? 1 : 0
            let tailnetFlag: Int32 = planes.tailnetEnabled ? 1 : 0
            let reply = self.callCoreString {
                yamlText.withCString { meho_reload_ex($0, proxyFlag, tailnetFlag) }
            }
            if let data = reply.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(BasicResponse.self, from: data),
               parsed.ok {
                self.currentSplitTunnel = nextSplit
                self.currentTailnetDomains = nextDomains
                if needsRouteReapply {
                    meho_notify_network_change()
                }
                self.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: true)
            }
            completionHandler(Data(reply.utf8))
        }

        if needsRouteReapply {
            let updatedSettings = buildNetworkSettings(from: tunInfo)
            setTunnelNetworkSettings(updatedSettings) { settingsErr in
                if let settingsErr {
                    let escaped = settingsErr.localizedDescription.replacingOccurrences(of: "\"", with: "\\\"")
                    completionHandler(Data("{\"ok\":false,\"error\":\"setTunnelNetworkSettings failed: \(escaped)\"}".utf8))
                    return
                }
                DispatchQueue.global(qos: .userInitiated).async(execute: applyReload)
            }
        } else {
            DispatchQueue.global(qos: .userInitiated).async(execute: applyReload)
        }
    }

    private func enrichStatusWithFootprint(_ rawJSON: String) -> String {
        guard let data = rawJSON.data(using: .utf8),
              var obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return rawJSON
        }
        obj["physFootprintBytes"] = ExtensionMemory.physFootprintBytes()
        obj["memoryLimitBytes"] = MehoConstants.memoryHardLimitBytes
        guard let enriched = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: enriched, encoding: .utf8) else {
            return rawJSON
        }
        return text
    }

    private func extractTunSettings(yamlText: String, planes: MehoPlaneState) -> TunSettingsResponse? {
        let proxyFlag: Int32 = planes.proxyEnabled ? 1 : 0
        let tailnetFlag: Int32 = planes.tailnetEnabled ? 1 : 0
        let json = callCoreString {
            yamlText.withCString { meho_extract_tun_settings_ex($0, proxyFlag, tailnetFlag) }
        }
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TunSettingsResponse.self, from: data)
    }

    private func buildNetworkSettings(from info: TunSettingsResponse) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = NSNumber(value: info.mtu ?? 1500)
        let splitTunnel = info.splitTunnel ?? false
        let dnsServer = info.dnsServer ?? "198.18.0.2"

        let ipv4 = NEIPv4Settings(
            addresses: [info.inet4 ?? "198.18.0.1"],
            subnetMasks: [info.inet4Mask ?? "255.255.0.0"]
        )
        let ipv6 = NEIPv6Settings(
            addresses: [info.inet6 ?? "fdfe:dcba:9876::1"],
            networkPrefixLengths: [NSNumber(value: info.inet6Prefix ?? 126)]
        )

        if splitTunnel {
            // True OS-level Split-Tunnel (Tailnet Only): capture ONLY Tailnet ranges & TUN DNS.
            // 100% of public traffic and public DNS bypass utun and stay on cellular/Wi-Fi natively.
            ipv4.includedRoutes = [
                NEIPv4Route(destinationAddress: "100.64.0.0", subnetMask: "255.192.0.0"),
                NEIPv4Route(destinationAddress: dnsServer, subnetMask: "255.255.255.255"),
            ]
            ipv4.excludedRoutes = []
            ipv6.includedRoutes = [
                NEIPv6Route(destinationAddress: "fd7a:115c:a1e0::", networkPrefixLength: 48),
            ]
            ipv6.excludedRoutes = []

            let domains = (info.tailnetDomains?.isEmpty == false) ? info.tailnetDomains! : ["ts.net"]
            let dns = NEDNSSettings(servers: [dnsServer])
            dns.matchDomains = domains
            dns.searchDomains = domains
            dns.matchDomainsNoSearch = false
            settings.dnsSettings = dns
        } else {
            ipv4.includedRoutes = [NEIPv4Route.default()]
            // Keep LAN direct; intentionally do NOT exclude 100.64.0.0/10 so Tailscale enters TUN.
            ipv4.excludedRoutes = [
                NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0"),
                NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
                NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
                NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0"),
                NEIPv4Route(destinationAddress: "169.254.0.0", subnetMask: "255.255.0.0"),
            ]
            ipv6.includedRoutes = [NEIPv6Route.default()]
            // Intentionally do NOT exclude fd7a:115c:a1e0::/48 so Tailscale IPv6 enters TUN.
            ipv6.excludedRoutes = [
                NEIPv6Route(destinationAddress: "::1", networkPrefixLength: 128),
                NEIPv6Route(destinationAddress: "fe80::", networkPrefixLength: 10),
            ]
            let dns = NEDNSSettings(servers: [dnsServer])
            dns.matchDomains = [""]
            settings.dnsSettings = dns
        }

        settings.ipv4Settings = ipv4
        settings.ipv6Settings = ipv6
        return settings
    }

    private func startPathMonitor() {
        stopPathMonitor()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let sig = "\(path.status)-\(path.availableInterfaces.map(\.name).joined(separator: ","))"
            if let prev = self.lastInterfaceSignature, prev != sig, path.status == .satisfied {
                meho_notify_network_change()
            }
            self.lastInterfaceSignature = sig
        }
        monitor.start(queue: monitorQueue)
        pathMonitor = monitor
    }

    private func stopPathMonitor() {
        pathMonitor?.cancel()
        pathMonitor = nil
        lastInterfaceSignature = nil
    }

    private func startWidgetSnapshotTimer() {
        stopWidgetSnapshotTimer()
        let timer = DispatchSource.makeTimerSource(queue: monitorQueue)
        timer.schedule(deadline: .now() + 10, repeating: 30)
        timer.setEventHandler { [weak self] in
            self?.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: false)
        }
        timer.resume()
        widgetTimer = timer
    }

    private func stopWidgetSnapshotTimer() {
        widgetTimer?.cancel()
        widgetTimer = nil
    }

    private func publishTunnelWidgetSnapshot(connected: Bool, reloadWidgets: Bool) {
        var snap = MehoWidgetSnapshotStore.load()
        let configSnap = MehoWidgetSnapshot.fallbackFromConfig(connected: connected)
        let planes = MehoPlaneStore.load()
        snap.connected = connected
        snap.proxyEnabled = connected && planes.proxyEnabled
        snap.tailnetEnabled = connected && planes.tailnetEnabled
        snap.splitTunnel = !snap.proxyEnabled && snap.tailnetEnabled
        snap.statusText = connected ? planes.connectedTitle : "Standby"
        snap.countryLabel = configSnap.countryLabel
        if snap.activeProxyName.isEmpty || snap.activeProxyName == "PROXY" {
            snap.activeProxyName = configSnap.activeProxyName
        }
        if snap.tailscaleHostname.isEmpty || snap.tailscaleHostname == "tailnet" {
            snap.tailscaleHostname = configSnap.tailscaleHostname
        }
        if connected {
            let statusReq = #"{"action":"status"}"#
            let raw = callCoreString { statusReq.withCString { meho_handle_ipc($0) } }
            if let data = raw.data(using: .utf8),
               let live = try? JSONDecoder().decode(TunnelStatus.self, from: data) {
                snap.routingMode = live.routingMode
                snap.proxyEnabled = live.proxyEnabled ?? snap.proxyEnabled
                snap.tailnetEnabled = live.tailnetEnabled ?? snap.tailnetEnabled
                snap.splitTunnel = live.splitTunnel ?? (!snap.proxyEnabled && snap.tailnetEnabled)
                var livePlanes = planes
                livePlanes.proxyEnabled = snap.proxyEnabled
                livePlanes.tailnetEnabled = snap.tailnetEnabled
                snap.statusText = livePlanes.connectedTitle
                snap.downSpeed = live.downSpeed
                snap.upSpeed = live.upSpeed
                snap.downTotal = live.downTotal
                snap.upTotal = live.upTotal
                snap.connectionsCount = live.connectionsCount
                snap.uptimeSeconds = live.uptimeSeconds
            }
            snap.physFootprintBytes = ExtensionMemory.physFootprintBytes()
            snap.memoryLimitBytes = MehoConstants.memoryHardLimitBytes
        } else {
            snap.downSpeed = 0
            snap.upSpeed = 0
            snap.connectionsCount = 0
            snap.physFootprintBytes = 0
        }
        snap.updatedAt = Date()
        MehoWidgetSnapshotStore.save(snap)
        if reloadWidgets {
            MehoWidgetSnapshotStore.reloadAllWidgets()
        }
    }

    private func callCoreString(_ block: () -> UnsafeMutablePointer<CChar>?) -> String {
        guard let ptr = block() else { return "" }
        defer { meho_free_string(ptr) }
        return String(cString: ptr)
    }

    private func tunnelError(_ message: String) -> NSError {
        NSError(domain: "MehoTunnel", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
