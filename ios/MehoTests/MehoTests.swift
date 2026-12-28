import XCTest
@testable import Meho

final class MehoTests: XCTestCase {
    func testParseVLESSRealityAndGenerateHeadscaleYAML() throws {
        let uri = "vless://11111111-2222-3333-4444-555555555555@edge.example.invalid:443?encryption=none&security=reality&sni=swdist.apple.com&fp=chrome&pbk=TESTPUBKEY&sid=abcd&flow=xtls-rprx-vision&type=tcp#Edge-US"
        let node = try MehoQuickConfig.parseVLESS(uri)
        XCTAssertEqual(node.name, "Edge-US")
        XCTAssertEqual(node.server, "edge.example.invalid")
        XCTAssertEqual(node.port, 443)
        XCTAssertEqual(node.security, "reality")

        var input = QuickSetupInput()
        input.vlessURI = uri
        input.tailscaleEnabled = true
        input.headscaleControlURL = "https://hs.example.invalid:8443"
        input.headscaleAuthKey = "tskey-auth-placeholder"
        input.tailscaleHostname = "ipad-test"
        input.tailscaleBaseDomain = "corp.example"

        let yaml = try MehoQuickConfig.generateYAML(from: input)
        XCTAssertTrue(yaml.contains("type: vless"))
        XCTAssertTrue(yaml.contains("type: tailscale"))
        XCTAssertTrue(yaml.contains("control-url: \"https://hs.example.invalid:8443\""))
        XCTAssertTrue(yaml.contains("\"+.corp.example\": \"tailscale://TAILSCALE\""))
    }

    func testSurgicalNodeAndCountryRuleEditing() {
        let base = MehoQuickConfig.starterTemplateYAML()
        let vless = EditableVLESSNode(
            name: "Edge-JP",
            server: "198.51.100.10",
            port: 443,
            uuid: "11111111-2222-3333-4444-555555555555",
            security: "reality",
            serverName: "swdist.apple.com",
            publicKey: "PUBKEY",
            shortID: "abcd"
        )
        let withNode = MehoYAMLConfigEditor.upsertVLESS(vless, in: base)
        let parsed = MehoYAMLConfigEditor.parseNodes(from: withNode)
        XCTAssertEqual(parsed.vless.count, 1)
        XCTAssertEqual(parsed.vless.first?.name, "Edge-JP")
        XCTAssertNotNil(parsed.tailscale)
        XCTAssertTrue(withNode.contains("IP-CIDR,198.51.100.10/32,DIRECT,no-resolve"))

        var switches = BuiltinRuleSwitches()
        switches.countryMode = .jp
        switches.cnAppsDirect = false
        switches.appleDirect = true
        let switched = MehoYAMLConfigEditor.applyRuleSwitches(switches, in: withNode)
        XCTAssertTrue(switched.contains("GEOIP,jp,DIRECT"))
        XCTAssertTrue(switched.contains("DOMAIN-SUFFIX,jp,DIRECT"))
        XCTAssertFalse(switched.contains("GEOIP,cn,DIRECT"))
        XCTAssertFalse(switched.contains("GEOSITE,geolocation-!cn,PROXY"))
        XCTAssertTrue(switched.contains("GEOSITE,apple,DIRECT"))
        XCTAssertTrue(switched.contains("DOMAIN-SUFFIX,tv.apple.com,PROXY"))
        XCTAssertTrue(switched.contains("IP-CIDR,17.0.0.0/8,DIRECT,no-resolve"))
        XCTAssertTrue(switched.contains("AND,((NETWORK,UDP),(DST-PORT,123)),DIRECT"))

        let detected = MehoYAMLConfigEditor.detectSwitches(from: switched)
        XCTAssertEqual(detected.countryMode, .jp)
        XCTAssertTrue(detected.appleDirect)
        XCTAssertFalse(detected.cnAppsDirect)

        // Verify mynix-aligned CN rules: exact WeChat/XHS, GEOSITE,cn, GEOSITE,geolocation-!cn before GEOIP,cn, no blanket qq.com.
        var cnSwitches = BuiltinRuleSwitches()
        cnSwitches.countryMode = .cn
        cnSwitches.cnAppsDirect = true
        cnSwitches.appleDirect = true
        cnSwitches.overseasFastProxy = true
        let cnYAML = MehoYAMLConfigEditor.applyRuleSwitches(cnSwitches, in: switched)
        XCTAssertTrue(cnYAML.contains("DOMAIN-SUFFIX,weixin.qq.com,DIRECT"))
        XCTAssertTrue(cnYAML.contains("DOMAIN-SUFFIX,xhslink.com,DIRECT"))
        XCTAssertTrue(cnYAML.contains("GEOSITE,steam@cn,DIRECT"))
        XCTAssertTrue(cnYAML.contains("GEOSITE,cn,DIRECT"))
        XCTAssertTrue(cnYAML.contains("GEOSITE,gfw,PROXY"))
        XCTAssertTrue(cnYAML.contains("GEOSITE,geolocation-!cn,PROXY"))
        XCTAssertTrue(cnYAML.contains("\"geosite:cn,private\":"))
        XCTAssertFalse(cnYAML.contains("DOMAIN-SUFFIX,qq.com,DIRECT"))
        let nonCNIdx = cnYAML.range(of: "GEOSITE,geolocation-!cn,PROXY")?.lowerBound
        let geoIPIdx = cnYAML.range(of: "GEOIP,cn,DIRECT")?.lowerBound
        XCTAssertNotNil(nonCNIdx)
        XCTAssertNotNil(geoIPIdx)
        if let a = nonCNIdx, let b = geoIPIdx {
            XCTAssertLessThan(a, b)
        }
    }

    func testIPCRequestEncoding() throws {
        let req = MehoIPCRequest.select(group: "PROXY", proxy: "Edge-US")
        let data = try req.encoded()
        let decoded = try JSONDecoder().decode(MehoIPCRequest.self, from: data)
        XCTAssertEqual(decoded.action, "select")
        XCTAssertEqual(decoded.group, "PROXY")
        XCTAssertEqual(decoded.proxy, "Edge-US")
    }

    @MainActor
    func testPrivacyStoreDefaultsAndLifecycle() {
        let suiteName = "com.example.meho.tests.privacy.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = MehoPrivacyStore(defaults: defaults)
        XCTAssertTrue(store.isMasked)
        XCTAssertFalse(store.isRevealed)
        XCTAssertEqual(store.endpoint(server: "198.51.100.10", port: 443), "***.***.***.***:****")
        XCTAssertEqual(store.endpoint(server: "2001:db8:85a3::8a2e:370:7334", port: 443), "[****::****]:****")
        XCTAssertEqual(store.url("https://hs.example.org:8443"), "https://***.****.***:****")

        store.toggleReveal()
        XCTAssertFalse(store.isMasked)
        XCTAssertTrue(store.isRevealed)
        XCTAssertEqual(store.endpoint(server: "198.51.100.10", port: 443), "198.51.100.10:443")

        // Background re-masks automatically
        store.hide()
        XCTAssertTrue(store.isMasked)
        XCTAssertFalse(store.isRevealed)
    }

    func testSensitiveRedactorLogsAndYAML() {
        let logLine = "[Tailscale](TAILSCALE) netcheck: [v1] report: udp=true portmap= v4a=198.51.100.25:11845 v6a=[2001:db8:3302:3ea0:68c7:451e:b033:7e22]:56896 derp=999 derpdist=27v4:240ms,999v4:171ms ep=[192.168.1.14:54112]"
        let redactedLog = MehoRedactor.redactText(logLine)
        XCTAssertFalse(redactedLog.contains("198.51.100.25"))
        XCTAssertFalse(redactedLog.contains("11845"))
        XCTAssertFalse(redactedLog.contains("2001:db8"))
        XCTAssertFalse(redactedLog.contains("56896"))
        XCTAssertFalse(redactedLog.contains("192.168.1.14"))
        XCTAssertFalse(redactedLog.contains("54112"))
        XCTAssertTrue(redactedLog.contains("v4a=***.***.***.***:****"))
        XCTAssertTrue(redactedLog.contains("v6a=[****::****]:****"))
        XCTAssertTrue(redactedLog.contains("udp=true"))
        XCTAssertTrue(redactedLog.contains("derpdist=27v4:240ms,999v4:171ms"))

        let metaLine = "06:16:30 INFO v1.19.36 loaded geoip.metadb and config.yaml -> api.example.org:443 tskey-auth-secret123 11111111-2222-3333-4444-555555555555"
        let redactedMeta = MehoRedactor.redactText(metaLine)
        XCTAssertTrue(redactedMeta.contains("06:16:30"))
        XCTAssertTrue(redactedMeta.contains("v1.19.36"))
        XCTAssertTrue(redactedMeta.contains("geoip.metadb"))
        XCTAssertTrue(redactedMeta.contains("config.yaml"))
        XCTAssertFalse(redactedMeta.contains("api.example.org"))
        XCTAssertFalse(redactedMeta.contains("443"))
        XCTAssertFalse(redactedMeta.contains("secret123"))
        XCTAssertFalse(redactedMeta.contains("11111111-2222"))

        let yaml = """
        proxies:
          - name: "Edge-1"
            type: vless
            server: 198.51.100.10
            port: 8443
            uuid: "11111111-2222-3333-4444-555555555555"
            servername: "swdist.apple.com"
            reality-opts:
              public-key: "SUPERSECRETKEY123"
              short-id: "abcd1234"
          - name: "TAILSCALE"
            type: tailscale
            control-url: "https://hs.example.org:8443"
            auth-key: "tskey-auth-abcdef"
        rules:
          - IP-CIDR,198.51.100.10/32,DIRECT,no-resolve
        """
        let redactedYAML = MehoRedactor.redactYAML(yaml)
        XCTAssertFalse(redactedYAML.contains("198.51.100.10"))
        XCTAssertFalse(redactedYAML.contains("8443"))
        XCTAssertFalse(redactedYAML.contains("11111111-2222"))
        XCTAssertFalse(redactedYAML.contains("swdist.apple.com"))
        XCTAssertFalse(redactedYAML.contains("SUPERSECRETKEY123"))
        XCTAssertFalse(redactedYAML.contains("abcd1234"))
        XCTAssertFalse(redactedYAML.contains("hs.example.org"))
        XCTAssertFalse(redactedYAML.contains("abcdef"))
        XCTAssertTrue(redactedYAML.contains("Edge-1"))
    }

    func testAdaptiveViewportMetricsAcrossPadWindowedPhoneAndDuo() {
        // 1. Maximized full-screen iPad (display R-corner 9.5pt only -> no traffic lights)
        let padFull = MehoViewportMetrics.resolve(
            isPhone: false,
            windowSize: CGSize(width: 744, height: 1133),
            screenSize: CGSize(width: 744, height: 1133),
            safeArea: UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0),
            isRTL: false,
            barRegion: NSDirectionalEdgeInsets(top: 24, leading: 9.5, bottom: 0, trailing: 9.5),
            barTopOverride: 24
        )
        XCTAssertFalse(padFull.hasWindowControls)
        XCTAssertEqual(padFull.headerLeadingInset, 20)
        XCTAssertTrue(padFull.usesTwoColumnRules)
        XCTAssertFalse(padFull.isCompactWidth)

        // 2. Narrow tiled iPadOS 27 non-fullscreen window with top-left traffic lights (leading=66)
        let padTiled = MehoViewportMetrics.resolve(
            isPhone: false,
            windowSize: CGSize(width: 417, height: 1133),
            screenSize: CGSize(width: 744, height: 1133),
            safeArea: UIEdgeInsets(top: 32, left: 0, bottom: 20, right: 0),
            isRTL: false,
            barRegion: NSDirectionalEdgeInsets(top: 34, leading: 66, bottom: 0, trailing: 9.5),
            barTopOverride: 34
        )
        XCTAssertTrue(padTiled.hasWindowControls)
        XCTAssertEqual(padTiled.headerLeadingInset, 70)
        XCTAssertEqual(padTiled.headerTopPad, 2)
        XCTAssertTrue(padTiled.isCompactWidth)
        XCTAssertTrue(padTiled.isTightHeader)
        XCTAssertFalse(padTiled.usesTwoColumnRules)

        // 3. Mid-screen floating iPad window (safeArea.top == 0, traffic lights leading=66)
        let padFloating = MehoViewportMetrics.resolve(
            isPhone: false,
            windowSize: CGSize(width: 680, height: 780),
            screenSize: CGSize(width: 1024, height: 1366),
            safeArea: .zero,
            isRTL: false,
            barRegion: NSDirectionalEdgeInsets(top: 2, leading: 66, bottom: 0, trailing: 9.5),
            barTopOverride: 2
        )
        XCTAssertTrue(padFloating.hasWindowControls)
        XCTAssertEqual(padFloating.headerLeadingInset, 70)
        XCTAssertTrue(padFloating.usesTwoColumnRules)

        // 4. Standard iPhone portrait (393×852)
        let iphone = MehoViewportMetrics.resolve(
            isPhone: true,
            windowSize: CGSize(width: 393, height: 852),
            screenSize: CGSize(width: 393, height: 852),
            safeArea: UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0),
            isRTL: false,
            barRegion: nil
        )
        XCTAssertFalse(iphone.hasWindowControls)
        XCTAssertTrue(iphone.isCompactWidth)
        XCTAssertTrue(iphone.isTightHeader)
        XCTAssertFalse(iphone.reclaimsDuoOuterLowerWidth)
        XCTAssertFalse(iphone.usesTwoColumnRules)

        // 5. Folded iPhone Duo outer portrait (466×678, top-right camera+clock island width=84)
        let duoFolded = MehoViewportMetrics.resolve(
            isPhone: true,
            windowSize: CGSize(width: 466, height: 678),
            screenSize: CGSize(width: 466, height: 678),
            safeArea: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
            isRTL: false,
            barRegion: nil
        )
        XCTAssertTrue(duoFolded.reclaimsDuoOuterLowerWidth)
        XCTAssertEqual(duoFolded.headerTrailingInset, 94)
        XCTAssertEqual(duoFolded.heroTrailingInset, 94)
        XCTAssertEqual(duoFolded.bodyHorizontalInset, 16)
        XCTAssertTrue(duoFolded.isCompactWidth)
        XCTAssertFalse(duoFolded.usesTwoColumnRules)

        // 6. Unfolded iPhone Duo inner screen (669×951, 55pt R-corners -> regular 2-column workbench)
        let duoUnfolded = MehoViewportMetrics.resolve(
            isPhone: true,
            windowSize: CGSize(width: 669, height: 951),
            screenSize: CGSize(width: 669, height: 951),
            safeArea: UIEdgeInsets(top: 16, left: 0, bottom: 20, right: 0),
            isRTL: false,
            barRegion: nil
        )
        XCTAssertFalse(duoUnfolded.hasWindowControls)
        XCTAssertFalse(duoUnfolded.reclaimsDuoOuterLowerWidth)
        XCTAssertEqual(duoUnfolded.headerTopPad, 6)
        XCTAssertEqual(duoUnfolded.headerLeadingInset, 20)
        XCTAssertFalse(duoUnfolded.isCompactWidth)
        XCTAssertTrue(duoUnfolded.usesTwoColumnRules)
    }

    func testWidgetSnapshotRoundTripAndBounds() throws {
        let snap = MehoWidgetSnapshot.placeholder
        XCTAssertEqual(snap.shortCountryCode, "CN")
        XCTAssertGreaterThan(snap.memoryRatio, 0.25)
        XCTAssertLessThan(snap.memoryRatio, 0.40)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try encoder.encode(snap)
        let decoded = try decoder.decode(MehoWidgetSnapshot.self, from: data)
        XCTAssertEqual(decoded.activeProxyName, snap.activeProxyName)
        XCTAssertEqual(decoded.tailscaleHostname, snap.tailscaleHostname)
        XCTAssertEqual(decoded.routingMode, .rule)
        XCTAssertEqual(decoded.connected, true)
        XCTAssertEqual(decoded.proxyEnabled, true)
        XCTAssertEqual(decoded.tailnetEnabled, true)
        XCTAssertEqual(decoded.splitTunnel, false)
        XCTAssertEqual(decoded.planeSummary, "Proxy · Tailnet")

        var planes = MehoPlaneState()
        planes.setPlanes(proxy: false, tailnet: true)
        XCTAssertTrue(planes.isSplitTunnel)
        XCTAssertEqual(planes.connectedTitle, "Tailnet Only")
        planes.setPlanes(proxy: false, tailnet: false)
        XCTAssertFalse(planes.isAnyEnabled)
        planes.restoreLastActive()
        XCTAssertFalse(planes.proxyEnabled)
        XCTAssertTrue(planes.tailnetEnabled)
    }
}
