#ifndef MEHO_CORE_H
#define MEHO_CORE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Free any heap-allocated C string returned by meho_* functions.
void meho_free_string(char *ptr);

// Return JSON {"core":"meho","version":"0.1.0","mihomo":"..."}.
char *meho_version(void);

// Inspect YAML and return normalized TUN settings JSON for NEPacketTunnelProvider:
// {"ok":true,"inet4":"198.18.0.1","inet4Mask":"255.255.0.0","inet4Prefix":16,
//  "inet6":"fdfe:dcba:9876::1","inet6Prefix":126,"dnsServer":"198.18.0.2",
//  "mtu":1500,"tailscaleProxies":["TAILSCALE"]}
char *meho_extract_tun_settings(const char *yaml_text);

// Plane-aware variant returning splitTunnel & tailnetDomains alongside TUN settings.
char *meho_extract_tun_settings_ex(
    const char *yaml_text,
    int32_t proxy_enabled,
    int32_t tailnet_enabled
);

// Start Mihomo core inside PacketTunnelProvider using a dup()'d utun file descriptor.
// Returns JSON {"ok":true} or {"ok":false,"error":"..."}.
char *meho_start(
    const char *home_dir,
    const char *yaml_text,
    int32_t tun_fd,
    int32_t mtu,
    int64_t mem_limit_bytes
);

// Plane-aware start supporting independent Proxy and Tailnet toggles.
char *meho_start_ex(
    const char *home_dir,
    const char *yaml_text,
    int32_t tun_fd,
    int32_t mtu,
    int64_t mem_limit_bytes,
    int32_t proxy_enabled,
    int32_t tailnet_enabled
);

// Gracefully stop Mihomo core and release TUN/Tailscale resources.
void meho_stop(void);

// Hot-reload Mihomo YAML while keeping the active utun descriptor.
// Returns JSON {"ok":true} or {"ok":false,"error":"..."}.
char *meho_reload(const char *yaml_text);

// Plane-aware hot-reload updating active Proxy and Tailnet planes.
char *meho_reload_ex(
    const char *yaml_text,
    int32_t proxy_enabled,
    int32_t tailnet_enabled
);

// Notify Mihomo core after an iOS NWPathMonitor default-route / interface change.
void meho_notify_network_change(void);

// Unified JSON RPC handler for in-process IPC from the main SwiftUI app.
// Request JSON: {"action":"status|proxies|select|delay|mode|logs|connections|gc", ...}
// Response JSON: {"ok":true, ...} or {"ok":false,"error":"..."}
char *meho_handle_ipc(const char *request_json);

#ifdef __cplusplus
}
#endif

#endif // MEHO_CORE_H
