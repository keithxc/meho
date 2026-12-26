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
}
