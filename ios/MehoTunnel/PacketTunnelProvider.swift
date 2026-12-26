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

        guard let tunInfo = extractTunSettings(yamlText: yamlText), tunInfo.ok else {
            let msg = extractTunSettings(yamlText: yamlText)?.error ?? "Invalid YAML configuration"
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
            let startResult = self.callCoreString {
                homeDir.withCString { homePtr in
                    yamlText.withCString { yamlPtr in
                        meho_start(homePtr, yamlPtr, dupFD, mtu, MehoConstants.goMemoryBudgetBytes)
                    }
                }
            }

            if let data = startResult.data(using: .utf8),
               let parsed = try? JSONDecoder().decode(BasicResponse.self, from: data),
               parsed.ok {
                MehoPaths.saveLastError(nil)
                self.startPathMonitor()
                self.startWidgetSnapshotTimer()
                self.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: true)
                self.logger.info("Meho tunnel started (fd=\(dupFD), mtu=\(mtu))")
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
            let reply = handleReloadMessage()
            completionHandler(Data(reply.utf8))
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
            } else if request.action == "set_mode" || request.action == "select" {
                self.publishTunnelWidgetSnapshot(connected: true, reloadWidgets: true)
            }
            completionHandler(Data(reply.utf8))
        }
    }

    private func handleReloadMessage() -> String {
        guard let yamlText = try? String(contentsOf: MehoPaths.configFileURL, encoding: .utf8),
              !yamlText.isEmpty else {
            return #"{"ok":false,"error":"config.yaml is missing or empty"}"#
        }
        return callCoreString {
            yamlText.withCString { meho_reload($0) }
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

    private func extractTunSettings(yamlText: String) -> TunSettingsResponse? {
        let json = callCoreString {
            yamlText.withCString { meho_extract_tun_settings($0) }
        }
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(TunSettingsResponse.self, from: data)
    }

    private func buildNetworkSettings(from info: TunSettingsResponse) -> NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        settings.mtu = NSNumber(value: info.mtu ?? 1500)

        let ipv4 = NEIPv4Settings(
            addresses: [info.inet4 ?? "198.18.0.1"],
            subnetMasks: [info.inet4Mask ?? "255.255.0.0"]
        )
        ipv4.includedRoutes = [NEIPv4Route.default()]
        // Keep LAN direct; intentionally do NOT exclude 100.64.0.0/10 so Tailscale enters TUN.
        ipv4.excludedRoutes = [
            NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
            NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0"),
            NEIPv4Route(destinationAddress: "169.254.0.0", subnetMask: "255.255.0.0"),
        ]
        settings.ipv4Settings = ipv4

        let ipv6 = NEIPv6Settings(
            addresses: [info.inet6 ?? "fdfe:dcba:9876::1"],
            networkPrefixLengths: [NSNumber(value: info.inet6Prefix ?? 126)]
        )
        ipv6.includedRoutes = [NEIPv6Route.default()]
        // Intentionally do NOT exclude fd7a:115c:a1e0::/48 so Tailscale IPv6 enters TUN.
        ipv6.excludedRoutes = [
            NEIPv6Route(destinationAddress: "::1", networkPrefixLength: 128),
            NEIPv6Route(destinationAddress: "fe80::", networkPrefixLength: 10),
        ]
        settings.ipv6Settings = ipv6

        let dns = NEDNSSettings(servers: [info.dnsServer ?? "198.18.0.2"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns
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
        snap.connected = connected
        snap.statusText = connected ? "Connected" : "Standby"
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
