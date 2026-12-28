package com.keithxc.meho.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MehoCoreLogicTest {

    @Test
    fun privacyRedactsEndpointsUrlsDomainsAndKeys() {
        assertEquals("***.***.***.***:****", MehoRedactor.maskEndpoint("203.0.113.10", 443))
        assertEquals("[****::****]:****", MehoRedactor.maskEndpoint("2001:db8::1", 443))
        assertEquals("https://***.****.***:****", MehoRedactor.maskURL("https://hs.example.org:8443"))
        assertEquals("*.***.***", MehoRedactor.maskDomain("*.example.org"))

        val line = "06:16:30 INFO v1.19.36 loaded geoip.metadb and config.yaml -> api.example.org:443 tskey-auth-secret123 11111111-2222-3333-4444-555555555555"
        val redacted = MehoRedactor.redactText(line)
        assertTrue(redacted.contains("geoip.metadb"))
        assertTrue(redacted.contains("config.yaml"))
        assertFalse(redacted.contains("api.example.org"))
        assertFalse(redacted.contains("tskey-auth-secret123"))
        assertFalse(redacted.contains("11111111-2222-3333-4444-555555555555"))
    }

    @Test
    fun privacyRedactsSensitiveYamlKeys() {
        val sample = """
            proxies:
              - name: "edge-1"
                type: vless
                server: "203.0.113.10"
                port: 443
                uuid: "11111111-2222-3333-4444-555555555555"
                control-url: "https://hs.example.org:8443"
                auth-key: "tskey-auth-secret999"
        """.trimIndent()
        val out = MehoRedactor.redactYAML(sample)
        assertFalse(out.contains("203.0.113.10"))
        assertFalse(out.contains("443"))
        assertFalse(out.contains("11111111-2222-3333-4444-555555555555"))
        assertFalse(out.contains("hs.example.org"))
        assertFalse(out.contains("tskey-auth-secret999"))
        assertTrue(out.contains("edge-1"))
    }

    @Test
    fun privacyStoreDefaultsMaskedAndRehides() {
        val store = MehoPrivacyStore(null)
        assertTrue(store.isMasked)
        store.toggleReveal()
        assertFalse(store.isMasked)
        store.hide()
        assertTrue(store.isMasked)
    }

    @Test
    fun vlessUriParserHandlesRealityAndIPv6() {
        val uri = "vless://11111111-2222-3333-4444-555555555555@[2001:db8::9]:8443?encryption=none&flow=xtls-rprx-vision&security=reality&sni=swdist.apple.com&fp=chrome&pbk=pubKey123&sid=ab12&type=tcp#Edge-v6"
        val parsed = MehoQuickConfig.parseVLESS(uri)
        assertEquals("Edge-v6", parsed.name)
        assertEquals("2001:db8::9", parsed.server)
        assertEquals(8443, parsed.port)
        assertEquals("reality", parsed.security)
        assertEquals("swdist.apple.com", parsed.serverName)
        assertEquals("pubKey123", parsed.publicKey)
        assertEquals("ab12", parsed.shortID)
    }

    @Test
    fun yamlEditorUpsertsNodesAndSwitches() {
        var yaml = MehoQuickConfig.starterTemplateYAML()
        val node = EditableVLESSNode(
            name = "0-test",
            server = "203.0.113.5",
            port = 443,
            uuid = "11111111-2222-3333-4444-555555555555",
            security = "reality",
            serverName = "swdist.apple.com",
            publicKey = "pk-test",
            shortID = "ab12"
        )
        yaml = MehoYAMLConfigEditor.upsertVLESS(node, yaml)
        val parsed = MehoYAMLConfigEditor.parseNodes(yaml)
        assertEquals(1, parsed.vless.size)
        assertEquals("0-test", parsed.vless.first().name)
        assertNotNull(parsed.tailscale)

        val switches = BuiltinRuleSwitches(
            countryMode = CountryDirectMode.JP,
            tailnetSplit = true,
            lanDirect = true,
            appleDirect = true,
            cnAppsDirect = false,
            overseasFastProxy = true,
            blockInvalidDomains = true,
            antiDNSLeak = true
        )
        yaml = MehoYAMLConfigEditor.applyRuleSwitches(switches, yaml)
        val detected = MehoYAMLConfigEditor.detectSwitches(yaml)
        assertEquals(CountryDirectMode.JP, detected.countryMode)
        assertTrue(detected.tailnetSplit)
        assertTrue(detected.antiDNSLeak)
        assertFalse(detected.cnAppsDirect)
        assertFalse(yaml.contains("GEOSITE,geolocation-!cn,PROXY"))
        assertTrue(yaml.contains("GEOSITE,apple,DIRECT"))
        assertTrue(yaml.contains("AND,((NETWORK,UDP),(DST-PORT,123)),DIRECT"))

        val cnYAML = MehoYAMLConfigEditor.applyRuleSwitches(BuiltinRuleSwitches(), yaml)
        assertTrue(cnYAML.contains("DOMAIN-SUFFIX,weixin.qq.com,DIRECT"))
        assertTrue(cnYAML.contains("DOMAIN-SUFFIX,xhslink.com,DIRECT"))
        assertTrue(cnYAML.contains("GEOSITE,steam@cn,DIRECT"))
        assertTrue(cnYAML.contains("GEOSITE,cn,DIRECT"))
        assertTrue(cnYAML.contains("GEOSITE,gfw,PROXY"))
        assertTrue(cnYAML.contains("GEOSITE,geolocation-!cn,PROXY"))
        assertTrue(cnYAML.contains("\"geosite:cn,private\":"))
        assertFalse(cnYAML.contains("DOMAIN-SUFFIX,qq.com,DIRECT"))
        assertTrue(cnYAML.indexOf("GEOSITE,geolocation-!cn,PROXY") < cnYAML.indexOf("GEOIP,cn,DIRECT"))
    }

    @Test
    fun planeStateTracksSplitTunnelAndRestoresLastActive() {
        var planes = MehoPlaneState()
        planes = planes.withPlanes(proxy = false, tailnet = true)
        assertTrue(planes.isSplitTunnel)
        assertEquals("Tailnet Only", planes.connectedTitle)
        assertEquals("Tailnet · Split", planes.shortSummary)
        planes = planes.withPlanes(proxy = false, tailnet = false)
        assertFalse(planes.isAnyEnabled)
        planes = planes.restoredLastActive()
        assertFalse(planes.proxyEnabled)
        assertTrue(planes.tailnetEnabled)
    }

    @Test
    fun formattersMatchExpectedStrings() {
        assertEquals("0 B/s", MehoFormat.speed(0))
        assertEquals("1.5 KB", MehoFormat.bytes(1536))
        assertEquals("8.0 MB", MehoFormat.bytes(8L * 1024L * 1024L))
        assertEquals("02m 05s", MehoFormat.uptime(125))
        assertEquals("1h 01m 01s", MehoFormat.uptime(3661))
    }
}
