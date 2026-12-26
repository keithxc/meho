package main

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"runtime/debug"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/component/resolver"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	"gopkg.in/yaml.v3"
)

const (
	mehoAppVersion         = "0.1.0"
	defaultMemoryLimit     = 26 * 1024 * 1024 // Leave headroom under iOS 50 MiB Jetsam limit.
	defaultGCPercent       = 15
	defaultMTU             = 1500
	defaultInet4CIDR       = "198.18.0.1/16"
	defaultInet6CIDR       = "fdfe:dcba:9876::1/126"
	defaultTailscaleState  = "tailscale"
)

type TunSettingsInfo struct {
	OK               bool     `json:"ok"`
	Error            string   `json:"error,omitempty"`
	Inet4            string   `json:"inet4"`
	Inet4Mask        string   `json:"inet4Mask"`
	Inet4Prefix      int      `json:"inet4Prefix"`
	Inet6            string   `json:"inet6"`
	Inet6Prefix      int      `json:"inet6Prefix"`
	DNSServer        string   `json:"dnsServer"`
	MTU              int      `json:"mtu"`
	TailscaleProxies []string `json:"tailscaleProxies"`
}

type Engine struct {
	mu               sync.Mutex
	running          bool
	homeDir          string
	tunFD            int32
	mtu              int32
	startedAt        time.Time
	tailscaleProxies []string
	lastError        string
}

var (
	globalEngine     = &Engine{}
	safePathNameRe   = regexp.MustCompile(`[^a-zA-Z0-9._-]+`)
)

func configureMemoryBudget(limitBytes int64) {
	if limitBytes <= 0 {
		limitBytes = defaultMemoryLimit
	}
	debug.SetGCPercent(defaultGCPercent)
	debug.SetMemoryLimit(limitBytes)
}

func (e *Engine) Start(homeDir string, rawYAML []byte, tunFD int32, mtu int32, memLimit int64) error {
	e.mu.Lock()
	defer e.mu.Unlock()

	if e.running {
		e.stopLocked()
	}

	configureMemoryBudget(memLimit)

	if strings.TrimSpace(homeDir) == "" {
		closePlatformTunFDOnEarlyError(tunFD)
		return errors.New("home_dir is empty")
	}
	if err := os.MkdirAll(homeDir, 0o755); err != nil {
		closePlatformTunFDOnEarlyError(tunFD)
		return fmt.Errorf("create home_dir: %w", err)
	}
	C.SetHomeDir(homeDir)
	globalLogs.Start()

	if mtu <= 0 {
		mtu = defaultMTU
	}

	preparePlatformTunFD(tunFD)

	normalized, info, err := NormalizeIOSConfig(rawYAML, tunFD, mtu, homeDir)
	if err != nil {
		e.lastError = err.Error()
		closePlatformTunFDOnEarlyError(tunFD)
		return err
	}

	e.checkGeoFiles(homeDir, rawYAML)

	cfg, err := executor.ParseWithBytes(normalized)
	if err != nil {
		e.lastError = err.Error()
		globalLogs.Append("error", "Parse config failed: "+err.Error())
		closePlatformTunFDOnEarlyError(tunFD)
		return fmt.Errorf("parse mihomo config: %w", err)
	}

	executor.ApplyConfig(cfg, true)

	e.running = true
	e.homeDir = homeDir
	e.tunFD = tunFD
	e.mtu = int32(info.MTU)
	e.startedAt = time.Now()
	e.tailscaleProxies = info.TailscaleProxies
	e.lastError = ""

	runtime.GC()
	debug.FreeOSMemory()

	globalLogs.Append("info", fmt.Sprintf(
		"Meho %s started (Mihomo %s, tun_fd=%d, mtu=%d, tailscale=%v)",
		mehoAppVersion, C.Version, tunFD, info.MTU, info.TailscaleProxies,
	))

	e.warmupTailscaleProxies(info.TailscaleProxies)
	return nil
}

func (e *Engine) Reload(rawYAML []byte) error {
	e.mu.Lock()
	defer e.mu.Unlock()

	if !e.running {
		return errors.New("core is not running")
	}

	normalized, info, err := NormalizeIOSConfig(rawYAML, e.tunFD, e.mtu, e.homeDir)
	if err != nil {
		e.lastError = err.Error()
		return err
	}

	cfg, err := executor.ParseWithBytes(normalized)
	if err != nil {
		e.lastError = err.Error()
		globalLogs.Append("error", "Reload parse failed: "+err.Error())
		return fmt.Errorf("parse mihomo config: %w", err)
	}

	executor.ApplyConfig(cfg, true)
	e.tailscaleProxies = info.TailscaleProxies
	e.lastError = ""

	runtime.GC()
	debug.FreeOSMemory()
	globalLogs.Append("info", "Configuration reloaded")
	e.warmupTailscaleProxies(info.TailscaleProxies)
	return nil
}

func (e *Engine) Stop() {
	e.mu.Lock()
	defer e.mu.Unlock()
	e.stopLocked()
}

func (e *Engine) stopLocked() {
	if !e.running {
		return
	}
	e.running = false
	globalLogs.Append("info", "Stopping Mihomo core")
	executor.Shutdown()
	e.tailscaleProxies = nil
	runtime.GC()
	debug.FreeOSMemory()
}

func (e *Engine) NotifyNetworkChange() {
	e.mu.Lock()
	running := e.running
	e.mu.Unlock()
	if !running {
		return
	}
	iface.FlushCache()
	resolver.ResetConnection()
	globalLogs.Append("info", "Network path changed; flushed interface cache and reset DNS")
}

func (e *Engine) checkGeoFiles(homeDir string, rawYAML []byte) {
	upper := strings.ToUpper(string(rawYAML))
	if strings.Contains(upper, "GEOIP,") {
		metadb := filepath.Join(homeDir, "geoip.metadb")
		mmdb := filepath.Join(homeDir, "Country.mmdb")
		if _, err1 := os.Stat(metadb); err1 != nil {
			if _, err2 := os.Stat(mmdb); err2 != nil {
				globalLogs.Append("warning", "GeoIP database not found in App Group (geoip.metadb / Country.mmdb); download in Config tab to avoid startup failure")
			}
		}
	}
	if strings.Contains(upper, "GEOSITE,") || strings.Contains(strings.ToLower(string(rawYAML)), "geosite:") {
		geosite := filepath.Join(homeDir, "geosite.dat")
		if _, err := os.Stat(geosite); err != nil {
			globalLogs.Append("warning", "GeoSite database not found in App Group (geosite.dat); download in Config tab if rules require GEOSITE")
		}
	}
}

func (e *Engine) warmupTailscaleProxies(names []string) {
	if len(names) == 0 {
		return
	}
	proxies := tunnel.Proxies()
	for _, name := range names {
		p, ok := proxies[name]
		if !ok {
			continue
		}
		go func(proxyName string, proxy C.Proxy) {
			ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
			defer cancel()
			globalLogs.Append("info", fmt.Sprintf("[Tailscale](%s) warming up tsnet node", proxyName))
			meta := &C.Metadata{
				NetWork: C.TCP,
				DstIP:   netip.MustParseAddr("100.100.100.100"),
				DstPort: 53,
			}
			conn, err := proxy.DialContext(ctx, meta)
			if conn != nil {
				_ = conn.Close()
			}
			if err != nil {
				log.Debugln("[Tailscale](%s) warmup probe finished: %v", proxyName, err)
			}
		}(name, p)
	}
}

func ExtractTunSettings(rawYAML []byte) (*TunSettingsInfo, error) {
	_, info, err := NormalizeIOSConfig(rawYAML, 0, defaultMTU, "")
	return info, err
}

func NormalizeIOSConfig(rawYAML []byte, tunFD int32, mtu int32, homeDir string) ([]byte, *TunSettingsInfo, error) {
	if len(strings.TrimSpace(string(rawYAML))) == 0 {
		return nil, nil, errors.New("config.yaml is empty")
	}

	var doc map[string]any
	if err := yaml.Unmarshal(rawYAML, &doc); err != nil {
		return nil, nil, fmt.Errorf("invalid YAML: %w", err)
	}
	if doc == nil {
		return nil, nil, errors.New("config.yaml parsed as empty document")
	}

	// Disable standalone listener ports & HTTP controller inside the 50 MiB iOS extension.
	doc["port"] = 0
	doc["socks-port"] = 0
	doc["redir-port"] = 0
	doc["tproxy-port"] = 0
	doc["mixed-port"] = 0
	doc["allow-lan"] = false
	doc["external-controller"] = ""
	doc["geo-auto-update"] = false

	// Ensure DNS is enabled for in-process TUN hijack without binding port 53.
	dnsMap := ensureStringMap(doc, "dns")
	dnsMap["enable"] = true
	dnsMap["listen"] = ""
	if _, ok := dnsMap["enhanced-mode"]; !ok {
		dnsMap["enhanced-mode"] = "fake-ip"
	}

	// Determine IPv4 / IPv6 TUN CIDRs aligned with user's fake-ip-range or tun section.
	tunMap := ensureStringMap(doc, "tun")
	inet4CIDR := firstStringFromField(tunMap["inet4-address"])
	if inet4CIDR == "" {
		if fakeRange, ok := dnsMap["fake-ip-range"].(string); ok && strings.Contains(fakeRange, "/") {
			inet4CIDR = fakeRange
		} else {
			inet4CIDR = defaultInet4CIDR
		}
	}
	inet6CIDR := firstStringFromField(tunMap["inet6-address"])
	if inet6CIDR == "" {
		inet6CIDR = defaultInet6CIDR
	}

	p4, err := netip.ParsePrefix(inet4CIDR)
	if err != nil || !p4.Addr().Is4() {
		p4 = netip.MustParsePrefix(defaultInet4CIDR)
		inet4CIDR = defaultInet4CIDR
	}
	p6, err := netip.ParsePrefix(inet6CIDR)
	if err != nil || !p6.Addr().Is6() {
		p6 = netip.MustParsePrefix(defaultInet6CIDR)
		inet6CIDR = defaultInet6CIDR
	}

	effectiveMTU := int(mtu)
	if effectiveMTU <= 0 {
		effectiveMTU = defaultMTU
	}

	tunMap["enable"] = true
	tunMap["stack"] = "gvisor"
	tunMap["auto-route"] = false
	tunMap["auto-detect-interface"] = false
	tunMap["strict-route"] = false
	tunMap["mtu"] = effectiveMTU
	tunMap["inet4-address"] = []string{inet4CIDR}
	tunMap["inet6-address"] = []string{inet6CIDR}
	tunMap["dns-hijack"] = []string{"any:53", "tcp://any:53"}
	if tunFD > 0 {
		tunMap["file-descriptor"] = int(tunFD)
	}

	// Normalize Tailscale proxies so state-dir persists safely inside the App Group homeDir.
	tsProxies := normalizeTailscaleProxies(doc, homeDir)

	out, err := yaml.Marshal(doc)
	if err != nil {
		return nil, nil, fmt.Errorf("marshal normalized YAML: %w", err)
	}

	info := &TunSettingsInfo{
		OK:               true,
		Inet4:            p4.Addr().String(),
		Inet4Mask:        ipv4PrefixMask(p4.Bits()),
		Inet4Prefix:      p4.Bits(),
		Inet6:            p6.Addr().String(),
		Inet6Prefix:      p6.Bits(),
		DNSServer:        p4.Addr().Next().String(),
		MTU:              effectiveMTU,
		TailscaleProxies: tsProxies,
	}
	return out, info, nil
}

func normalizeTailscaleProxies(doc map[string]any, homeDir string) []string {
	rawProxies, ok := doc["proxies"].([]any)
	if !ok {
		return nil
	}
	var names []string
	for _, item := range rawProxies {
		pm, ok := item.(map[string]any)
		if !ok {
			continue
		}
		typ, _ := pm["type"].(string)
		if !strings.EqualFold(typ, "tailscale") {
			continue
		}
		name, _ := pm["name"].(string)
		if name == "" {
			name = "tailscale"
		}
		names = append(names, name)

		// Force relative safe path under C.Path.HomeDir so tsnet persists in App Group.
		safeSub := safePathNameRe.ReplaceAllString(strings.ToLower(name), "-")
		safeSub = strings.Trim(safeSub, "-.")
		if safeSub == "" {
			safeSub = "default"
		}
		stateDir, _ := pm["state-dir"].(string)
		if stateDir == "" || filepath.IsAbs(stateDir) || strings.Contains(stateDir, "..") {
			stateDir = filepath.Join(defaultTailscaleState, safeSub)
			pm["state-dir"] = stateDir
		}
		if homeDir != "" {
			_ = os.MkdirAll(filepath.Join(homeDir, stateDir), 0o700)
		}
		if _, hasUDP := pm["udp"]; !hasUDP {
			pm["udp"] = true
		}
	}
	return names
}

func ensureStringMap(parent map[string]any, key string) map[string]any {
	if v, ok := parent[key].(map[string]any); ok && v != nil {
		return v
	}
	m := map[string]any{}
	parent[key] = m
	return m
}

func firstStringFromField(v any) string {
	switch val := v.(type) {
	case string:
		return strings.TrimSpace(val)
	case []any:
		for _, item := range val {
			if s, ok := item.(string); ok && strings.TrimSpace(s) != "" {
				return strings.TrimSpace(s)
			}
		}
	case []string:
		for _, s := range val {
			if strings.TrimSpace(s) != "" {
				return strings.TrimSpace(s)
			}
		}
	}
	return ""
}

func ipv4PrefixMask(bits int) string {
	if bits < 0 || bits > 32 {
		bits = 16
	}
	var mask uint32
	if bits > 0 {
		mask = ^uint32(0) << (32 - bits)
	}
	return fmt.Sprintf("%d.%d.%d.%d", byte(mask>>24), byte(mask>>16), byte(mask>>8), byte(mask))
}
