import XCTest
@testable import Miho

final class MihoTests: XCTestCase {
    func testParseVLESSRealityAndGenerateHeadscaleYAML() throws {
        let uri = "vless://11111111-2222-3333-4444-555555555555@edge.example.invalid:443?encryption=none&security=reality&sni=swdist.apple.com&fp=chrome&pbk=TESTPUBKEY&sid=abcd&flow=xtls-rprx-vision&type=tcp#Edge-US"
        let node = try MihoQuickConfig.parseVLESS(uri)
        XCTAssertEqual(node.name, "Edge-US")
        XCTAssertEqual(node.server, "edge.example.invalid")
        XCTAssertEqual(node.port, 443)
        XCTAssertEqual(node.security, "reality")
        XCTAssertEqual(node.serverName, "swdist.apple.com")
        XCTAssertEqual(node.publicKey, "TESTPUBKEY")
        XCTAssertEqual(node.shortID, "abcd")
        XCTAssertEqual(node.flow, "xtls-rprx-vision")

        var input = QuickSetupInput()
        input.vlessURI = uri
        input.tailscaleEnabled = true
        input.headscaleControlURL = "https://hs.example.invalid:8443"
        input.headscaleAuthKey = "tskey-auth-placeholder"
        input.tailscaleHostname = "ipad-test"
        input.tailscaleBaseDomain = "corp.example"

        let yaml = try MihoQuickConfig.generateYAML(from: input)
        XCTAssertTrue(yaml.contains("type: vless"))
        XCTAssertTrue(yaml.contains("type: tailscale"))
        XCTAssertTrue(yaml.contains("control-url: \"https://hs.example.invalid:8443\""))
        XCTAssertTrue(yaml.contains("\"+.corp.example\": \"tailscale://TAILSCALE\""))
        XCTAssertTrue(yaml.contains("IP-CIDR,100.64.0.0/10,TAILNET,no-resolve"))
        XCTAssertTrue(yaml.contains("IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve"))
        XCTAssertTrue(yaml.contains("DOMAIN,hs.example.invalid,DIRECT"))
    }

    func testIPCRequestEncoding() throws {
        let req = MihoIPCRequest.select(group: "PROXY", proxy: "Edge-US")
        let data = try req.encoded()
        let decoded = try JSONDecoder().decode(MihoIPCRequest.self, from: data)
        XCTAssertEqual(decoded.action, "select")
        XCTAssertEqual(decoded.group, "PROXY")
        XCTAssertEqual(decoded.proxy, "Edge-US")
    }
}
