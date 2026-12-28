package main

import (
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strings"
	"testing"

	"github.com/metacubex/mihomo/component/geodata"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"gopkg.in/yaml.v3"
)

func TestNormalizeIOSConfigSetsSafeTunAndTailscaleStateDir(t *testing.T) {
	tmp := t.TempDir()
	input := `
mixed-port: 7890
external-controller: 127.0.0.1:9090
dns:
  enable: true
  listen: 0.0.0.0:1053
  fake-ip-range: 198.18.0.1/16
proxies:
  - name: VLESS-Edge
    type: vless
    server: edge.example.invalid
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    network: tcp
  - name: Home-Tailnet
    type: tailscale
    control-url: https://headscale.example.invalid:8443
    state-dir: /unsafe/abs/path
    hostname: ipad-test
tun:
  enable: true
  stack: mixed
  auto-route: true
  auto-detect-interface: true
`
	out, info, err := NormalizeIOSConfig([]byte(input), 42, 1500, tmp)
	if err != nil {
		t.Fatalf("NormalizeIOSConfig failed: %v", err)
	}
	if !info.OK || info.Inet4 != "198.18.0.1" || info.Inet4Mask != "255.255.0.0" || info.DNSServer != "198.18.0.2" {
		t.Fatalf("unexpected tun info: %+v", info)
	}
	if len(info.TailscaleProxies) != 1 || info.TailscaleProxies[0] != "Home-Tailnet" {
		t.Fatalf("unexpected tailscale proxies: %+v", info.TailscaleProxies)
	}

	var parsed map[string]any
	if err := yaml.Unmarshal(out, &parsed); err != nil {
		t.Fatalf("unmarshal output: %v", err)
	}
	if parsed["mixed-port"] != 0 || parsed["external-controller"] != "" || parsed["geo-auto-update"] != false {
		t.Fatalf("expected iOS listener/controller overrides, got %v %v %v", parsed["mixed-port"], parsed["external-controller"], parsed["geo-auto-update"])
	}
	tunMap := parsed["tun"].(map[string]any)
	if tunMap["stack"] != "gvisor" || tunMap["auto-route"] != false || tunMap["auto-detect-interface"] != false || tunMap["file-descriptor"] != 42 {
		t.Fatalf("unexpected normalized tun map: %+v", tunMap)
	}
	dnsMap := parsed["dns"].(map[string]any)
	if dnsMap["listen"] != "" || dnsMap["enable"] != true {
		t.Fatalf("unexpected normalized dns map: %+v", dnsMap)
	}

	proxies := parsed["proxies"].([]any)
	ts := proxies[1].(map[string]any)
	stateDir, _ := ts["state-dir"].(string)
	if stateDir != filepath.Join("tailscale", "home-tailnet") {
		t.Fatalf("expected safe relative state-dir, got %q", stateDir)
	}
	if _, err := os.Stat(filepath.Join(tmp, stateDir)); err != nil {
		t.Fatalf("expected state dir to be created: %v", err)
	}
}

func TestLogRingDetectsTailscaleAuthURL(t *testing.T) {
	ring := &LogRing{entries: make([]LogEntry, 0, maxLogEntries)}
	ring.Append("info", "[Tailscale](TAILSCALE) To authenticate, visit: https://headscale.example.invalid:8443/register/mkey:abc123")
	entries, authURL, note := ring.Snapshot(0, 50)
	if len(entries) != 1 {
		t.Fatalf("expected 1 entry, got %d", len(entries))
	}
	if authURL != "https://headscale.example.invalid:8443/register/mkey:abc123" {
		t.Fatalf("unexpected authURL: %q", authURL)
	}
	if !strings.Contains(strings.ToLower(note), "auth") {
		t.Fatalf("unexpected note: %q", note)
	}
}

func TestNormalizeTailnetOnlySplitTunnel(t *testing.T) {
	tmp := t.TempDir()
	input := `
mode: rule
dns:
  enable: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  nameserver:
    - https://1.1.1.1/dns-query#PROXY
    - https://8.8.8.8/dns-query#PROXY
  proxy-server-nameserver:
    - https://dns.alidns.com/dns-query
  nameserver-policy:
    "+.corp.example": "tailscale://TAILSCALE"
    "+.ts.net": "tailscale://TAILSCALE"
    "geosite:cn,private":
      - https://dns.alidns.com/dns-query
proxies:
  - name: VLESS-Edge
    type: vless
    server: 198.51.100.10
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    network: tcp
  - name: TAILSCALE
    type: tailscale
    control-url: https://hs.example.invalid:8443
    hostname: phone-meho
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - VLESS-Edge
  - name: TAILNET
    type: select
    proxies:
      - TAILSCALE
      - DIRECT
rules:
  - IP-CIDR,100.64.0.0/10,TAILNET,no-resolve
  - DOMAIN-SUFFIX,corp.example,TAILNET
  - GEOSITE,cn,DIRECT
  - GEOIP,cn,DIRECT
  - MATCH,PROXY
`
	out, info, err := NormalizeConfigWithPlanes([]byte(input), 12, 1500, tmp, PlaneConfig{
		ProxyEnabled:   false,
		TailnetEnabled: true,
	})
	if err != nil {
		t.Fatalf("NormalizeConfigWithPlanes failed: %v", err)
	}
	if !info.SplitTunnel || info.ProxyEnabled || !info.TailnetEnabled {
		t.Fatalf("expected split-tunnel tailnet-only info, got %+v", info)
	}
	if len(info.TailscaleProxies) != 1 || info.TailscaleProxies[0] != "TAILSCALE" {
		t.Fatalf("unexpected tailscale proxies: %+v", info.TailscaleProxies)
	}
	if len(info.TailnetDomains) != 2 || info.TailnetDomains[0] != "corp.example" || info.TailnetDomains[1] != "ts.net" {
		t.Fatalf("unexpected tailnet domains: %+v", info.TailnetDomains)
	}

	text := string(out)
	if strings.Contains(text, "#PROXY") {
		t.Fatalf("split-tunnel DNS must not reference #PROXY:\n%s", text)
	}
	if strings.Contains(text, "VLESS-Edge") {
		t.Fatalf("split-tunnel should omit VLESS proxies and PROXY health checks:\n%s", text)
	}
	if strings.Contains(text, "GEOSITE,") || strings.Contains(text, "GEOIP,") {
		t.Fatalf("split-tunnel should not load GeoSite/GeoIP rules:\n%s", text)
	}

	var parsed map[string]any
	if err := yaml.Unmarshal(out, &parsed); err != nil {
		t.Fatalf("unmarshal output: %v", err)
	}
	dnsMap := parsed["dns"].(map[string]any)
	if dnsMap["enhanced-mode"] != "redir-host" {
		t.Fatalf("expected redir-host in split-tunnel, got %v", dnsMap["enhanced-mode"])
	}
	rules := parsed["rules"].([]any)
	if rules[len(rules)-1] != "MATCH,DIRECT" {
		t.Fatalf("expected MATCH,DIRECT in split-tunnel, got %v", rules[len(rules)-1])
	}
}

func TestNormalizeProxyOnlyStripsTailscale(t *testing.T) {
	tmp := t.TempDir()
	input := `
mode: rule
dns:
  enable: true
  nameserver-policy:
    "+.corp.example": "tailscale://TAILSCALE"
    "+.ts.net": "tailscale://TAILSCALE"
    "+.cn":
      - https://dns.alidns.com/dns-query
proxies:
  - name: VLESS-Edge
    type: vless
    server: 198.51.100.10
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    network: tcp
  - name: TAILSCALE
    type: tailscale
    hostname: phone-meho
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - VLESS-Edge
  - name: TAILNET
    type: select
    proxies:
      - TAILSCALE
      - DIRECT
rules:
  - IP-CIDR,100.64.0.0/10,TAILNET,no-resolve
  - DOMAIN-SUFFIX,corp.example,TAILNET
  - DOMAIN-SUFFIX,cn,DIRECT
  - MATCH,PROXY
`
	out, info, err := NormalizeConfigWithPlanes([]byte(input), 12, 1500, tmp, PlaneConfig{
		ProxyEnabled:   true,
		TailnetEnabled: false,
	})
	if err != nil {
		t.Fatalf("NormalizeConfigWithPlanes failed: %v", err)
	}
	if info.SplitTunnel || !info.ProxyEnabled || info.TailnetEnabled {
		t.Fatalf("expected proxy-only info, got %+v", info)
	}
	if len(info.TailscaleProxies) != 0 {
		t.Fatalf("expected zero tailscale proxies when Tailnet is off, got %+v", info.TailscaleProxies)
	}
	text := string(out)
	if strings.Contains(text, "tailscale://") || strings.Contains(text, "TAILNET") || strings.Contains(text, "type: tailscale") {
		t.Fatalf("proxy-only runtime config must omit Tailscale completely:\n%s", text)
	}
	if !strings.Contains(text, "VLESS-Edge") || !strings.Contains(text, "MATCH,PROXY") {
		t.Fatalf("proxy-only runtime config lost VLESS or MATCH,PROXY:\n%s", text)
	}
}

func TestNormalizeMissingGeoSiteFallback(t *testing.T) {
	tmp := t.TempDir()
	input := `
mode: rule
dns:
  enable: true
  nameserver-policy:
    "geosite:cn,private":
      - https://dns.alidns.com/dns-query
proxies:
  - name: VLESS-Edge
    type: vless
    server: 198.51.100.10
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    network: tcp
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - VLESS-Edge
rules:
  - GEOSITE,steam@cn,DIRECT
  - GEOSITE,cn,DIRECT
  - GEOSITE,apple,DIRECT
  - GEOSITE,icloud,DIRECT
  - GEOSITE,gfw,PROXY
  - GEOSITE,geolocation-!cn,PROXY
  - GEOIP,cn,DIRECT
  - MATCH,PROXY
`
	outNoGeo, _, err := NormalizeConfigWithPlanes([]byte(input), 0, 1500, tmp, PlaneConfig{
		ProxyEnabled:   true,
		TailnetEnabled: false,
	})
	if err != nil {
		t.Fatalf("NormalizeConfigWithPlanes without geo files failed: %v", err)
	}
	textNoGeo := string(outNoGeo)
	if strings.Contains(textNoGeo, "GEOSITE,") || strings.Contains(textNoGeo, "GEOIP,") || strings.Contains(textNoGeo, "geosite:") {
		t.Fatalf("expected missing geo files to fall back cleanly:\n%s", textNoGeo)
	}
	if !strings.Contains(textNoGeo, "DOMAIN-SUFFIX,apple.com,DIRECT") ||
		!strings.Contains(textNoGeo, "DOMAIN-SUFFIX,steamcontent.com,DIRECT") ||
		!strings.Contains(textNoGeo, "DOMAIN-SUFFIX,taobao.com,DIRECT") ||
		!strings.Contains(textNoGeo, "+.cn") {
		t.Fatalf("expected fallback domain rules & +.cn DNS policy:\n%s", textNoGeo)
	}

	// When geoip.metadb & geosite.dat exist, keep GEOSITE / GEOIP intact.
	if err := os.WriteFile(filepath.Join(tmp, "geosite.dat"), []byte("dummy"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(tmp, "geoip.metadb"), []byte("dummy"), 0o600); err != nil {
		t.Fatal(err)
	}
	outWithGeo, _, err := NormalizeConfigWithPlanes([]byte(input), 0, 1500, tmp, PlaneConfig{
		ProxyEnabled:   true,
		TailnetEnabled: false,
	})
	if err != nil {
		t.Fatalf("NormalizeConfigWithPlanes with geo files failed: %v", err)
	}
	textWithGeo := string(outWithGeo)
	if !strings.Contains(textWithGeo, "GEOSITE,cn,DIRECT") ||
		!strings.Contains(textWithGeo, "GEOSITE,apple,DIRECT") ||
		!strings.Contains(textWithGeo, "GEOIP,cn,DIRECT") ||
		!strings.Contains(textWithGeo, "geosite:cn,private") {
		t.Fatalf("expected GEOSITE/GEOIP preserved when files exist:\n%s", textWithGeo)
	}
}

func TestMihomoParsesAllPlaneModesAndGeoSiteMemory(t *testing.T) {
	tmp := t.TempDir()
	C.SetHomeDir(tmp)

	base := `
mode: rule
dns:
  enable: true
  ipv6: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.18.0.1/16
  default-nameserver:
    - 223.5.5.5
  nameserver:
    - https://1.1.1.1/dns-query#PROXY
  proxy-server-nameserver:
    - https://dns.alidns.com/dns-query
  direct-nameserver:
    - https://dns.alidns.com/dns-query
  nameserver-policy:
    "+.corp.example": "tailscale://TAILSCALE"
    "+.ts.net": "tailscale://TAILSCALE"
    "geosite:cn,private":
      - https://dns.alidns.com/dns-query
proxies:
  - name: VLESS-Edge
    type: vless
    server: 198.51.100.10
    port: 443
    uuid: 00000000-0000-0000-0000-000000000001
    tls: true
    network: tcp
  - name: TAILSCALE
    type: tailscale
    hostname: phone-meho
proxy-groups:
  - name: PROXY
    type: select
    proxies:
      - VLESS-Edge
  - name: TAILNET
    type: select
    proxies:
      - TAILSCALE
      - DIRECT
rules:
  - IP-CIDR,100.64.0.0/10,TAILNET,no-resolve
  - DOMAIN-SUFFIX,corp.example,TAILNET
  - AND,((NETWORK,UDP),(DST-PORT,123)),DIRECT
  - GEOSITE,steam@cn,DIRECT
  - GEOSITE,cn,DIRECT
  - DOMAIN-SUFFIX,tv.apple.com,PROXY
  - GEOSITE,apple,DIRECT
  - GEOSITE,icloud,DIRECT
  - GEOSITE,microsoft@cn,DIRECT
  - GEOSITE,onedrive,DIRECT
  - GEOSITE,sharepoint,DIRECT
  - GEOSITE,gfw,PROXY
  - GEOSITE,geolocation-!cn,PROXY
  - MATCH,PROXY
`
	for _, tc := range []struct {
		name   string
		planes PlaneConfig
	}{
		{"TailnetOnly", PlaneConfig{ProxyEnabled: false, TailnetEnabled: true}},
		{"ProxyOnly", PlaneConfig{ProxyEnabled: true, TailnetEnabled: false}},
		{"BothNoGeo", PlaneConfig{ProxyEnabled: true, TailnetEnabled: true}},
	} {
		out, _, err := NormalizeConfigWithPlanes([]byte(base), 0, 1500, tmp, tc.planes)
		if err != nil {
			t.Fatalf("%s normalize failed: %v", tc.name, err)
		}
		// Disable tun.enable for ParseWithBytes test (no real utun fd in unit tests).
		var parsed map[string]any
		_ = yaml.Unmarshal(out, &parsed)
		parsed["tun"].(map[string]any)["enable"] = false
		clean, _ := yaml.Marshal(parsed)
		if _, err := executor.ParseWithBytes(clean); err != nil {
			if strings.Contains(err.Error(), "with_gvisor") {
				t.Logf("%s skipped Mihomo tailscale parse (build without -tags with_gvisor)", tc.name)
				continue
			}
			t.Fatalf("%s executor.ParseWithBytes failed: %v\n%s", tc.name, err, string(clean))
		}
	}

	if geoPath := os.Getenv("MEHO_TEST_GEOSITE"); geoPath != "" {
		raw, err := os.ReadFile(geoPath)
		if err != nil {
			t.Fatalf("read MEHO_TEST_GEOSITE: %v", err)
		}
		if err := os.WriteFile(filepath.Join(tmp, "geosite.dat"), raw, 0o600); err != nil {
			t.Fatal(err)
		}
		out, _, err := NormalizeConfigWithPlanes([]byte(base), 0, 1500, tmp, PlaneConfig{ProxyEnabled: true, TailnetEnabled: true})
		if err != nil {
			t.Fatalf("with geosite normalize failed: %v", err)
		}
		var parsed map[string]any
		_ = yaml.Unmarshal(out, &parsed)
		parsed["tun"].(map[string]any)["enable"] = false
		clean, _ := yaml.Marshal(parsed)
		if _, err := executor.ParseWithBytes(clean); err != nil {
			t.Fatalf("with geosite executor.ParseWithBytes failed: %v", err)
		}
		geodata.ClearGeoSiteCache()
		runtime.GC()
		debug.FreeOSMemory()
		var ms runtime.MemStats
		runtime.ReadMemStats(&ms)
		t.Logf("After full mynix GEOSITE parse + ClearGeoSiteCache: HeapAlloc=%.2f MB, HeapInuse=%.2f MB, Sys=%.2f MB",
			float64(ms.HeapAlloc)/(1024*1024),
			float64(ms.HeapInuse)/(1024*1024),
			float64(ms.Sys)/(1024*1024),
		)
	}
}
