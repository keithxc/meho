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

	"github.com/metacubex/mihomo/component/geodata"
	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/component/resolver"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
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
	ProxyEnabled     bool     `json:"proxyEnabled"`
	TailnetEnabled   bool     `json:"tailnetEnabled"`
	SplitTunnel      bool     `json:"splitTunnel"`
	TailnetDomains   []string `json:"tailnetDomains,omitempty"`
}

type Engine struct {
	mu               sync.Mutex
	running          bool
	homeDir          string
	tunFD            int32
	mtu              int32
	startedAt        time.Time
	tailscaleProxies []string
	proxyEnabled     bool
	tailnetEnabled   bool
	splitTunnel      bool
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
	return e.StartWithPlanes(homeDir, rawYAML, tunFD, mtu, memLimit, defaultPlaneConfig)
}

func (e *Engine) StartWithPlanes(
	homeDir string,
	rawYAML []byte,
	tunFD int32,
	mtu int32,
	memLimit int64,
	planes PlaneConfig,
) error {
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

	normalized, info, err := NormalizeConfigWithPlanes(rawYAML, tunFD, mtu, homeDir, planes)
	if err != nil {
		e.lastError = err.Error()
		closePlatformTunFDOnEarlyError(tunFD)
		return err
	}

	cfg, err := executor.ParseWithBytes(normalized)
	if err != nil {
		e.lastError = err.Error()
		globalLogs.Append("error", "Parse config failed: "+err.Error())
		closePlatformTunFDOnEarlyError(tunFD)
		return fmt.Errorf("parse mihomo config: %w", err)
	}

	executor.ApplyConfig(cfg, true)
	geodata.ClearGeoSiteCache()
	geodata.ClearGeoIPCache()

	e.running = true
	e.homeDir = homeDir
	e.tunFD = tunFD
	e.mtu = int32(info.MTU)
	e.startedAt = time.Now()
	e.tailscaleProxies = info.TailscaleProxies
	e.proxyEnabled = info.ProxyEnabled
	e.tailnetEnabled = info.TailnetEnabled
	e.splitTunnel = info.SplitTunnel
	e.lastError = ""

	runtime.GC()
	debug.FreeOSMemory()

	globalLogs.Append("info", fmt.Sprintf(
		"Meho %s started (Mihomo %s, tun_fd=%d, mtu=%d, proxy=%v, tailnet=%v, split=%v, tailscale=%v)",
		mehoAppVersion, C.Version, tunFD, info.MTU, info.ProxyEnabled, info.TailnetEnabled, info.SplitTunnel, info.TailscaleProxies,
	))

	e.warmupTailscaleProxies(info.TailscaleProxies)
	return nil
}

func (e *Engine) Reload(rawYAML []byte) error {
	e.mu.Lock()
	planes := PlaneConfig{
		ProxyEnabled:   e.proxyEnabled,
		TailnetEnabled: e.tailnetEnabled,
	}
	if !planes.ProxyEnabled && !planes.TailnetEnabled {
		planes = defaultPlaneConfig
	}
	e.mu.Unlock()
	return e.ReloadWithPlanes(rawYAML, planes)
}

func (e *Engine) ReloadWithPlanes(rawYAML []byte, planes PlaneConfig) error {
	e.mu.Lock()
	defer e.mu.Unlock()

	if !e.running {
		return errors.New("core is not running")
	}

	normalized, info, err := NormalizeConfigWithPlanes(rawYAML, e.tunFD, e.mtu, e.homeDir, planes)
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
	geodata.ClearGeoSiteCache()
	geodata.ClearGeoIPCache()
	e.tailscaleProxies = info.TailscaleProxies
	e.proxyEnabled = info.ProxyEnabled
	e.tailnetEnabled = info.TailnetEnabled
	e.splitTunnel = info.SplitTunnel
	e.lastError = ""

	runtime.GC()
	debug.FreeOSMemory()
	globalLogs.Append("info", fmt.Sprintf(
		"Configuration reloaded (proxy=%v, tailnet=%v, split=%v)",
		info.ProxyEnabled, info.TailnetEnabled, info.SplitTunnel,
	))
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
	geodata.ClearGeoSiteCache()
	geodata.ClearGeoIPCache()
	e.tailscaleProxies = nil
	e.proxyEnabled = false
	e.tailnetEnabled = false
	e.splitTunnel = false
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
	return ExtractTunSettingsWithPlanes(rawYAML, defaultPlaneConfig)
}

func ExtractTunSettingsWithPlanes(rawYAML []byte, planes PlaneConfig) (*TunSettingsInfo, error) {
	_, info, err := NormalizeConfigWithPlanes(rawYAML, 0, defaultMTU, "", planes)
	return info, err
}

func NormalizeIOSConfig(rawYAML []byte, tunFD int32, mtu int32, homeDir string) ([]byte, *TunSettingsInfo, error) {
	return NormalizeConfigWithPlanes(rawYAML, tunFD, mtu, homeDir, defaultPlaneConfig)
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
