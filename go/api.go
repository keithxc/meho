package main

import (
	"context"
	"encoding/json"
	"fmt"
	"runtime"
	"runtime/debug"
	"sort"
	"strings"
	"time"

	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/common/utils"
	"github.com/metacubex/mihomo/component/profile/cachefile"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
	"net/netip"
	"sync"
)

var (
	customDelayMu sync.RWMutex
	customDelays  = map[string]uint16{}
)

type IPCRequest struct {
	Action  string `json:"action"`
	Group   string `json:"group,omitempty"`
	Proxy   string `json:"proxy,omitempty"`
	Mode    string `json:"mode,omitempty"`
	URL     string `json:"url,omitempty"`
	Timeout int    `json:"timeout,omitempty"`
	SinceID int64  `json:"sinceId,omitempty"`
	Limit   int    `json:"limit,omitempty"`
}

type ProxyItem struct {
	Name       string   `json:"name"`
	Type       string   `json:"type"`
	Now        string   `json:"now,omitempty"`
	All        []string `json:"all,omitempty"`
	Alive      bool     `json:"alive"`
	Delay      uint16   `json:"delay"`
	Selectable bool     `json:"selectable"`
	IsGroup    bool     `json:"isGroup"`
}

type StatusPayload struct {
	OK               bool     `json:"ok"`
	Running          bool     `json:"running"`
	Mode             string   `json:"mode"`
	MihomoVersion    string   `json:"mihomoVersion"`
	UptimeSeconds    int64    `json:"uptimeSeconds"`
	UpSpeed          int64    `json:"upSpeed"`
	DownSpeed        int64    `json:"downSpeed"`
	UpTotal          int64    `json:"upTotal"`
	DownTotal        int64    `json:"downTotal"`
	ConnectionsCount int      `json:"connectionsCount"`
	GoMemoryBytes    uint64   `json:"goMemoryBytes"`
	TailscaleProxies []string `json:"tailscaleProxies"`
	TailscaleAuthURL string   `json:"tailscaleAuthUrl,omitempty"`
	TailscaleNote    string   `json:"tailscaleNote,omitempty"`
	ProxyEnabled     bool     `json:"proxyEnabled"`
	TailnetEnabled   bool     `json:"tailnetEnabled"`
	SplitTunnel      bool     `json:"splitTunnel"`
	LastError        string   `json:"lastError,omitempty"`
}

func handleIPCJSON(raw string) string {
	var req IPCRequest
	if err := json.Unmarshal([]byte(raw), &req); err != nil {
		return marshalError("invalid ipc json: " + err.Error())
	}

	switch req.Action {
	case "status":
		return handleStatus()
	case "proxies":
		return handleProxies()
	case "select":
		return handleSelect(req.Group, req.Proxy)
	case "delay":
		return handleDelay(req.Proxy, req.URL, req.Timeout)
	case "mode":
		return handleMode(req.Mode)
	case "logs":
		return handleLogs(req.SinceID, req.Limit)
	case "clear_logs":
		globalLogs.Clear()
		return marshalJSON(map[string]any{"ok": true})
	case "gc":
		runtime.GC()
		debug.FreeOSMemory()
		return marshalJSON(map[string]any{"ok": true, "goMemoryBytes": coreMemoryBytes()})
	default:
		return marshalError("unknown action: " + req.Action)
	}
}

func coreMemoryBytes() uint64 {
	if runtime.GOOS == "android" {
		// On Android, Mihomo runs inside the app JVM process where /proc/self/statm RSS
		// includes ART, Android framework libraries, and mmap'd .so pages (~240 MB).
		// Report live Go core heap + stack footprint instead so the 50 MB gauge reflects Mihomo + tsnet.
		var ms runtime.MemStats
		runtime.ReadMemStats(&ms)
		return ms.HeapInuse + ms.StackInuse
	}
	return statistic.DefaultManager.Memory()
}

func handleStatus() string {
	globalEngine.mu.Lock()
	running := globalEngine.running
	startedAt := globalEngine.startedAt
	tsProxies := append([]string(nil), globalEngine.tailscaleProxies...)
	proxyEnabled := globalEngine.proxyEnabled
	tailnetEnabled := globalEngine.tailnetEnabled
	splitTunnel := globalEngine.splitTunnel
	lastErr := globalEngine.lastError
	globalEngine.mu.Unlock()

	var uptime int64
	if running && !startedAt.IsZero() {
		uptime = int64(time.Since(startedAt).Seconds())
	}
	upSpeed, downSpeed := statistic.DefaultManager.Now()
	upTotal, downTotal := statistic.DefaultManager.Total()
	snap := statistic.DefaultManager.Snapshot()
	_, authURL, tsNote := globalLogs.Snapshot(0, 1)

	return marshalJSON(StatusPayload{
		OK:               true,
		Running:          running,
		Mode:             tunnel.Mode().String(),
		MihomoVersion:    C.Version,
		UptimeSeconds:    uptime,
		UpSpeed:          upSpeed,
		DownSpeed:        downSpeed,
		UpTotal:          upTotal,
		DownTotal:        downTotal,
		ConnectionsCount: len(snap.Connections),
		GoMemoryBytes:    coreMemoryBytes(),
		TailscaleProxies: tsProxies,
		TailscaleAuthURL: authURL,
		TailscaleNote:    tsNote,
		ProxyEnabled:     proxyEnabled,
		TailnetEnabled:   tailnetEnabled,
		SplitTunnel:      splitTunnel,
		LastError:        lastErr,
	})
}

func lastRealDelay(name string, p C.Proxy) (uint16, bool) {
	hist := p.DelayHistory()
	if len(hist) > 0 {
		last := hist[len(hist)-1]
		if last.Delay > 0 && last.Delay < 0xffff {
			return last.Delay, true
		}
	}
	customDelayMu.RLock()
	if d, ok := customDelays[name]; ok && d > 0 && d < 0xffff {
		customDelayMu.RUnlock()
		return d, true
	}
	customDelayMu.RUnlock()
	return 0, false
}

func handleProxies() string {
	proxies := tunnel.Proxies()
	groups := make([]ProxyItem, 0)
	nodes := make([]ProxyItem, 0)

	for name, p := range proxies {
		if name == "GLOBAL" {
			continue
		}
		delay, alive := lastRealDelay(name, p)
		item := ProxyItem{
			Name:  name,
			Type:  p.Type().String(),
			Alive: alive,
			Delay: delay,
		}
		if group, ok := p.Adapter().(outboundgroup.ProxyGroup); ok {
			item.IsGroup = true
			item.Now = group.Now()
			if cur, exists := proxies[item.Now]; exists && delay == 0 {
				if curDelay, curAlive := lastRealDelay(item.Now, cur); curAlive {
					item.Delay = curDelay
					item.Alive = true
				}
			}
			members := group.Proxies()
			names := make([]string, 0, len(members))
			for _, m := range members {
				names = append(names, m.Name())
			}
			item.All = names
			_, item.Selectable = p.Adapter().(outboundgroup.SelectAble)
			groups = append(groups, item)
		} else {
			nodes = append(nodes, item)
		}
	}

	sort.Slice(groups, func(i, j int) bool { return groups[i].Name < groups[j].Name })
	sort.Slice(nodes, func(i, j int) bool { return nodes[i].Name < nodes[j].Name })

	return marshalJSON(map[string]any{
		"ok":     true,
		"groups": groups,
		"nodes":  nodes,
	})
}

func handleSelect(groupName, proxyName string) string {
	if groupName == "" || proxyName == "" {
		return marshalError("group and proxy are required")
	}
	proxies := tunnel.Proxies()
	p, ok := proxies[groupName]
	if !ok {
		return marshalError("group not found: " + groupName)
	}
	sel, ok := p.Adapter().(outboundgroup.SelectAble)
	if !ok {
		return marshalError("proxy group is not selectable: " + groupName)
	}
	if err := sel.Set(proxyName); err != nil {
		return marshalError(err.Error())
	}
	cachefile.Cache().SetSelected(groupName, proxyName)
	globalLogs.Append("info", fmt.Sprintf("Selected %s -> %s", groupName, proxyName))
	return marshalJSON(map[string]any{"ok": true, "group": groupName, "proxy": proxyName})
}

func handleDelay(proxyName, testURL string, timeoutMS int) string {
	if proxyName == "" {
		return marshalError("proxy is required")
	}
	if testURL == "" {
		testURL = "https://www.gstatic.com/generate_204"
	}
	if timeoutMS <= 0 || timeoutMS > 15000 {
		timeoutMS = 5000
	}

	proxies := tunnel.Proxies()
	p, ok := proxies[proxyName]
	if !ok {
		return marshalError("proxy not found: " + proxyName)
	}

	// For Tailscale outbounds (typically without exit-node internet), probe Tailnet MagicDNS RTT directly.
	if p.Type() == C.Tailscale {
		ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeoutMS)*time.Millisecond)
		defer cancel()
		start := time.Now()
		meta := &C.Metadata{
			NetWork: C.TCP,
			DstIP:   netip.MustParseAddr("100.100.100.100"),
			DstPort: 53,
		}
		conn, err := p.DialContext(ctx, meta)
		elapsed := uint16(max(time.Since(start).Milliseconds(), 1))
		if conn != nil {
			_ = conn.Close()
		}
		if err != nil {
			customDelayMu.Lock()
			delete(customDelays, proxyName)
			customDelayMu.Unlock()
			return marshalJSON(map[string]any{
				"ok":    false,
				"proxy": proxyName,
				"delay": 0,
				"error": err.Error(),
			})
		}
		customDelayMu.Lock()
		customDelays[proxyName] = elapsed
		customDelayMu.Unlock()
		return marshalJSON(map[string]any{
			"ok":    true,
			"proxy": proxyName,
			"delay": elapsed,
		})
	}

	expected, _ := utils.NewUnsignedRanges[uint16]("")
	ctx, cancel := context.WithTimeout(context.Background(), time.Duration(timeoutMS)*time.Millisecond)
	defer cancel()

	delay, err := p.URLTest(ctx, testURL, expected)
	if err != nil || delay == 0 || delay == 0xffff {
		errMsg := "timeout"
		if err != nil {
			errMsg = err.Error()
		}
		return marshalJSON(map[string]any{
			"ok":    false,
			"proxy": proxyName,
			"delay": 0,
			"error": errMsg,
		})
	}
	return marshalJSON(map[string]any{
		"ok":    true,
		"proxy": proxyName,
		"delay": delay,
	})
}

func handleMode(modeStr string) string {
	globalEngine.mu.Lock()
	split := globalEngine.running && globalEngine.splitTunnel
	globalEngine.mu.Unlock()
	if split {
		return marshalError("routing mode applies only when Proxy is enabled")
	}
	mode, ok := tunnel.ModeMapping[strings.ToLower(strings.TrimSpace(modeStr))]
	if !ok {
		return marshalError("invalid mode: " + modeStr)
	}
	tunnel.SetMode(mode)
	globalLogs.Append("info", "Routing mode changed to "+mode.String())
	return marshalJSON(map[string]any{"ok": true, "mode": mode.String()})
}

func handleLogs(sinceID int64, limit int) string {
	entries, authURL, tsNote := globalLogs.Snapshot(sinceID, limit)
	return marshalJSON(map[string]any{
		"ok":               true,
		"entries":          entries,
		"tailscaleAuthUrl": authURL,
		"tailscaleNote":    tsNote,
	})
}

func marshalJSON(v any) string {
	b, err := json.Marshal(v)
	if err != nil {
		return `{"ok":false,"error":"json marshal failed"}`
	}
	return string(b)
}

func marshalError(msg string) string {
	return marshalJSON(map[string]any{"ok": false, "error": msg})
}
