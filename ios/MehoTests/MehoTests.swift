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
        XCTAssertTrue(switched.contains("DOMAIN-SUFFIX,apple.com,DIRECT"))

        let detected = MehoYAMLConfigEditor.detectSwitches(from: switched)
        XCTAssertEqual(detected.countryMode, .jp)
        XCTAssertTrue(detected.appleDirect)
        XCTAssertFalse(detected.cnAppsDirect)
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
}
