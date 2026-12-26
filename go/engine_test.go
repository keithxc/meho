package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"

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
