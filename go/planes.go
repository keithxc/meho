package main

import (
	"errors"
	"fmt"
	"net/netip"
	"net/url"
	"os"
	"sort"
	"strings"

	"gopkg.in/yaml.v3"
)

type PlaneConfig struct {
	ProxyEnabled   bool
	TailnetEnabled bool
}

var defaultPlaneConfig = PlaneConfig{
	ProxyEnabled:   true,
	TailnetEnabled: true,
}

var (
	fallbackAppleRules = []string{
		"DOMAIN-SUFFIX,apple.com,DIRECT",
		"DOMAIN-SUFFIX,icloud.com,DIRECT",
		"DOMAIN-SUFFIX,cdn-apple.com,DIRECT",
		"DOMAIN-SUFFIX,mzstatic.com,DIRECT",
		"DOMAIN-SUFFIX,aaplimg.com,DIRECT",
	}
	fallbackSteamCNRules = []string{
		"DOMAIN-SUFFIX,steamcontent.com,DIRECT",
		"DOMAIN-SUFFIX,steamserver.net,DIRECT",
	}
	fallbackCNMajorRules = []string{
		"DOMAIN-SUFFIX,taobao.com,DIRECT",
		"DOMAIN-SUFFIX,tmall.com,DIRECT",
		"DOMAIN-SUFFIX,alicdn.com,DIRECT",
		"DOMAIN-SUFFIX,aliyuncs.com,DIRECT",
		"DOMAIN-SUFFIX,alipay.com,DIRECT",
		"DOMAIN-SUFFIX,jd.com,DIRECT",
		"DOMAIN-SUFFIX,360buyimg.com,DIRECT",
		"DOMAIN-SUFFIX,bilibili.com,DIRECT",
		"DOMAIN-SUFFIX,hdslb.com,DIRECT",
		"DOMAIN-SUFFIX,biliapi.net,DIRECT",
		"DOMAIN-SUFFIX,douyin.com,DIRECT",
		"DOMAIN-SUFFIX,bytedance.com,DIRECT",
		"DOMAIN-SUFFIX,toutiao.com,DIRECT",
		"DOMAIN-SUFFIX,baidu.com,DIRECT",
		"DOMAIN-SUFFIX,bdstatic.com,DIRECT",
		"DOMAIN-SUFFIX,zhihu.com,DIRECT",
		"DOMAIN-SUFFIX,weibo.com,DIRECT",
		"DOMAIN-SUFFIX,163.com,DIRECT",
		"DOMAIN-SUFFIX,126.net,DIRECT",
		"DOMAIN-SUFFIX,meituan.com,DIRECT",
		"DOMAIN-SUFFIX,dianping.com,DIRECT",
	}
)

func NormalizeConfigWithPlanes(
	rawYAML []byte,
	tunFD int32,
	mtu int32,
	homeDir string,
	planes PlaneConfig,
) ([]byte, *TunSettingsInfo, error) {
	if !planes.ProxyEnabled && !planes.TailnetEnabled {
		return nil, nil, errors.New("at least one plane (proxy or tailnet) must be enabled")
	}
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

	// Disable standalone listener ports & HTTP controller inside the mobile VPN extension.
	doc["port"] = 0
	doc["socks-port"] = 0
	doc["redir-port"] = 0
	doc["tproxy-port"] = 0
	doc["mixed-port"] = 0
	doc["allow-lan"] = false
	doc["external-controller"] = ""
	doc["geo-auto-update"] = false
	doc["geodata-loader"] = "memconservative"

	dnsMap := ensureStringMap(doc, "dns")
	dnsMap["enable"] = true
	dnsMap["listen"] = ""
	if _, ok := dnsMap["enhanced-mode"]; !ok {
		dnsMap["enhanced-mode"] = "fake-ip"
	}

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

	splitTunnel := !planes.ProxyEnabled && planes.TailnetEnabled
	var tsProxies []string
	var tailnetDomains []string

	if planes.TailnetEnabled {
		tsProxies = normalizeTailscaleProxies(doc, homeDir)
		tailnetDomains = extractTailnetDomains(doc, dnsMap)
		if splitTunnel {
			if len(tsProxies) == 0 {
				return nil, nil, errors.New("Tailscale proxy is not configured in config.yaml")
			}
			applyTailnetOnlySplitTunnel(doc, dnsMap, tsProxies, tailnetDomains)
		}
	} else {
		stripTailnetFromRuntime(doc, dnsMap)
	}

	if planes.ProxyEnabled && homeDir != "" {
		sanitizeMissingGeoData(doc, dnsMap, homeDir)
	}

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
		ProxyEnabled:     planes.ProxyEnabled,
		TailnetEnabled:   planes.TailnetEnabled,
		SplitTunnel:      splitTunnel,
		TailnetDomains:   tailnetDomains,
	}
	return out, info, nil
}

func applyTailnetOnlySplitTunnel(
	doc map[string]any,
	dnsMap map[string]any,
	tsProxies []string,
	tailnetDomains []string,
) {
	doc["mode"] = "rule"

	// Keep only tailscale proxies so VLESS fallback health-check loops do not run while Proxy is OFF.
	var onlyTS []any
	var controlHosts []string
	if rawProxies, ok := doc["proxies"].([]any); ok {
		for _, item := range rawProxies {
			pm, ok := item.(map[string]any)
			if !ok {
				continue
			}
			typ, _ := pm["type"].(string)
			if !strings.EqualFold(typ, "tailscale") {
				continue
			}
			onlyTS = append(onlyTS, pm)
			if ctrl, _ := pm["control-url"].(string); strings.TrimSpace(ctrl) != "" {
				if u, err := url.Parse(strings.TrimSpace(ctrl)); err == nil && u.Hostname() != "" {
					controlHosts = append(controlHosts, u.Hostname())
				}
			}
		}
	}
	doc["proxies"] = onlyTS

	tsMembers := make([]any, 0, len(tsProxies)+1)
	for _, name := range tsProxies {
		tsMembers = append(tsMembers, name)
	}
	tsMembers = append(tsMembers, "DIRECT")
	doc["proxy-groups"] = []any{
		map[string]any{
			"name":    "TAILNET",
			"type":    "select",
			"proxies": tsMembers,
		},
	}

	// Disable TLS/QUIC sniffer in split-tunnel mode to keep memory and CPU minimal.
	if sniffer, ok := doc["sniffer"].(map[string]any); ok {
		sniffer["enable"] = false
	}

	// Split-tunnel DNS: NEVER use fake-ip or #PROXY. Race global + domestic DoH so Headscale
	// and Android direct resolution work seamlessly both while roaming overseas and in China.
	directDoH := []string{
		"https://1.1.1.1/dns-query",
		"https://8.8.8.8/dns-query",
		"https://dns.alidns.com/dns-query",
	}
	dnsMap["enhanced-mode"] = "redir-host"
	delete(dnsMap, "fake-ip-filter")
	dnsMap["default-nameserver"] = []string{
		"1.1.1.1",
		"8.8.8.8",
		"223.5.5.5",
		"119.29.29.29",
	}
	dnsMap["nameserver"] = directDoH
	dnsMap["proxy-server-nameserver"] = directDoH
	dnsMap["direct-nameserver"] = directDoH
	dnsMap["direct-nameserver-follow-policy"] = false

	primaryTS := tsProxies[0]
	policy := map[string]any{}
	if existing, ok := dnsMap["nameserver-policy"].(map[string]any); ok {
		for k, v := range existing {
			if s, ok := v.(string); ok && strings.Contains(strings.ToLower(s), "tailscale://") {
				policy[k] = s
			}
		}
	}
	for _, domain := range tailnetDomains {
		key := "+." + domain
		if _, exists := policy[key]; !exists {
			policy[key] = "tailscale://" + primaryTS
		}
	}
	dnsMap["nameserver-policy"] = policy

	// Only Tailnet CIDRs and MagicDNS domains traverse tsnet; everything else is direct.
	rules := []string{
		"IP-CIDR,100.64.0.0/10,TAILNET,no-resolve",
		"IP-CIDR6,fd7a:115c:a1e0::/48,TAILNET,no-resolve",
	}
	for _, domain := range tailnetDomains {
		rules = append(rules, "DOMAIN-SUFFIX,"+domain+",TAILNET")
	}
	for _, host := range controlHosts {
		if addr, err := netip.ParseAddr(host); err == nil {
			if addr.Is6() {
				rules = append(rules, "IP-CIDR6,"+host+"/128,DIRECT,no-resolve")
			} else {
				rules = append(rules, "IP-CIDR,"+host+"/32,DIRECT,no-resolve")
			}
		} else {
			rules = append(rules, "DOMAIN,"+host+",DIRECT")
		}
	}
	rules = append(rules, "MATCH,DIRECT")
	doc["rules"] = rules
}

func stripTailnetFromRuntime(doc map[string]any, dnsMap map[string]any) {
	tsNames := map[string]bool{}
	if rawProxies, ok := doc["proxies"].([]any); ok {
		kept := make([]any, 0, len(rawProxies))
		for _, item := range rawProxies {
			pm, ok := item.(map[string]any)
			if !ok {
				kept = append(kept, item)
				continue
			}
			typ, _ := pm["type"].(string)
			if strings.EqualFold(typ, "tailscale") {
				name, _ := pm["name"].(string)
				if name == "" {
					name = "tailscale"
				}
				tsNames[strings.ToUpper(name)] = true
				continue
			}
			kept = append(kept, item)
		}
		doc["proxies"] = kept
	}

	if rawGroups, ok := doc["proxy-groups"].([]any); ok {
		keptGroups := make([]any, 0, len(rawGroups))
		for _, item := range rawGroups {
			gm, ok := item.(map[string]any)
			if !ok {
				keptGroups = append(keptGroups, item)
				continue
			}
			gName, _ := gm["name"].(string)
			if strings.EqualFold(gName, "TAILNET") {
				continue
			}
			if members, ok := gm["proxies"].([]any); ok {
				filtered := make([]any, 0, len(members))
				for _, m := range members {
					ms, _ := m.(string)
					if strings.EqualFold(ms, "TAILNET") || tsNames[strings.ToUpper(ms)] {
						continue
					}
					filtered = append(filtered, m)
				}
				if len(filtered) == 0 {
					filtered = append(filtered, "DIRECT")
				}
				gm["proxies"] = filtered
			}
			keptGroups = append(keptGroups, gm)
		}
		doc["proxy-groups"] = keptGroups
	}

	if rawRules, ok := doc["rules"].([]any); ok {
		keptRules := make([]any, 0, len(rawRules))
		for _, item := range rawRules {
			r, ok := item.(string)
			if !ok {
				keptRules = append(keptRules, item)
				continue
			}
			target := strings.ToUpper(ruleTarget(r))
			if target == "TAILNET" || tsNames[target] {
				continue
			}
			keptRules = append(keptRules, r)
		}
		doc["rules"] = keptRules
	}

	if policy, ok := dnsMap["nameserver-policy"].(map[string]any); ok {
		for k, v := range policy {
			if s, ok := v.(string); ok && strings.Contains(strings.ToLower(s), "tailscale://") {
				delete(policy, k)
			}
		}
	}
}

func extractTailnetDomains(doc map[string]any, dnsMap map[string]any) []string {
	seen := map[string]bool{}
	var domains []string
	add := func(raw string) {
		clean := strings.TrimSpace(raw)
		clean = strings.TrimPrefix(clean, "+.")
		clean = strings.TrimPrefix(clean, "*.")
		clean = strings.Trim(clean, ".")
		clean = strings.ToLower(clean)
		if clean == "" || seen[clean] {
			return
		}
		seen[clean] = true
		domains = append(domains, clean)
	}

	if policy, ok := dnsMap["nameserver-policy"].(map[string]any); ok {
		for k, v := range policy {
			if s, ok := v.(string); ok && strings.Contains(strings.ToLower(s), "tailscale://") {
				add(k)
			}
		}
	}
	if rawRules, ok := doc["rules"].([]any); ok {
		for _, item := range rawRules {
			r, ok := item.(string)
			if !ok {
				continue
			}
			parts := strings.Split(r, ",")
			if len(parts) >= 3 &&
				strings.EqualFold(strings.TrimSpace(parts[0]), "DOMAIN-SUFFIX") &&
				strings.EqualFold(strings.TrimSpace(parts[2]), "TAILNET") {
				add(parts[1])
			}
		}
	}
	add("ts.net")
	sort.SliceStable(domains, func(i, j int) bool {
		if domains[i] == "ts.net" {
			return false
		}
		if domains[j] == "ts.net" {
			return true
		}
		return domains[i] < domains[j]
	})
	return domains
}

func sanitizeMissingGeoData(doc map[string]any, dnsMap map[string]any, homeDir string) {
	hasSite := hasNamedFileIgnoreCase(homeDir, "geosite.dat")
	hasIP := hasNamedFileIgnoreCase(homeDir, "geoip.metadb") || hasNamedFileIgnoreCase(homeDir, "Country.mmdb")
	if hasSite && hasIP {
		return
	}

	if rawRules, ok := doc["rules"].([]any); ok {
		rewritten := make([]any, 0, len(rawRules))
		seen := map[string]bool{}
		appendRule := func(rule string) {
			up := strings.ToUpper(strings.TrimSpace(rule))
			if up == "" || seen[up] {
				return
			}
			seen[up] = true
			rewritten = append(rewritten, rule)
		}
		droppedSite := false
		droppedIP := false

		for _, item := range rawRules {
			r, ok := item.(string)
			if !ok {
				rewritten = append(rewritten, item)
				continue
			}
			trimmed := strings.TrimSpace(r)
			up := strings.ToUpper(trimmed)

			if !hasSite && strings.HasPrefix(up, "GEOSITE,") {
				droppedSite = true
				parts := strings.Split(trimmed, ",")
				if len(parts) >= 3 && strings.EqualFold(strings.TrimSpace(parts[2]), "DIRECT") {
					tag := strings.ToLower(strings.TrimSpace(parts[1]))
					switch tag {
					case "apple":
						for _, fb := range fallbackAppleRules {
							appendRule(fb)
						}
					case "steam@cn":
						for _, fb := range fallbackSteamCNRules {
							appendRule(fb)
						}
					case "cn":
						for _, fb := range fallbackCNMajorRules {
							appendRule(fb)
						}
					}
				}
				continue
			}

			if !hasIP && strings.HasPrefix(up, "GEOIP,") {
				droppedIP = true
				continue
			}

			appendRule(trimmed)
		}
		doc["rules"] = rewritten

		if droppedSite {
			globalLogs.Append("warning", "geosite.dat missing; using built-in fallback domain rules until GeoDB is downloaded")
		}
		if droppedIP {
			globalLogs.Append("warning", "geoip.metadb missing; skipping GEOIP rules until GeoDB is downloaded")
		}
	}

	if !hasSite {
		if policy, ok := dnsMap["nameserver-policy"].(map[string]any); ok {
			for k, v := range policy {
				low := strings.ToLower(strings.TrimSpace(k))
				if strings.HasPrefix(low, "geosite:") {
					delete(policy, k)
					if strings.Contains(low, "cn") {
						if _, exists := policy["+.cn"]; !exists {
							policy["+.cn"] = v
						}
					}
				}
			}
		}
	}
}

func hasNamedFileIgnoreCase(dir string, name string) bool {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return false
	}
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		if strings.EqualFold(e.Name(), name) {
			if info, err := e.Info(); err == nil && info.Size() > 0 {
				return true
			}
		}
	}
	return false
}

func ruleTarget(rule string) string {
	trimmed := strings.TrimSpace(rule)
	parts := strings.Split(trimmed, ",")
	if len(parts) < 2 {
		return ""
	}
	if strings.EqualFold(strings.TrimSpace(parts[0]), "MATCH") {
		return strings.TrimSpace(parts[1])
	}
	if strings.EqualFold(strings.TrimSpace(parts[0]), "AND") ||
		strings.EqualFold(strings.TrimSpace(parts[0]), "OR") ||
		strings.EqualFold(strings.TrimSpace(parts[0]), "NOT") {
		return strings.TrimSpace(parts[len(parts)-1])
	}
	if len(parts) >= 3 {
		return strings.TrimSpace(parts[2])
	}
	return ""
}
