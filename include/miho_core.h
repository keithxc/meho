#ifndef MIHO_CORE_H
#define MIHO_CORE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Free any heap-allocated C string returned by miho_* functions.
void miho_free_string(char *ptr);

// Return JSON {"core":"miho","version":"0.1.0","mihomo":"..."}.
char *miho_version(void);

// Inspect YAML and return normalized TUN settings JSON for NEPacketTunnelProvider:
// {"ok":true,"inet4":"198.18.0.1","inet4Mask":"255.255.0.0","inet4Prefix":16,
//  "inet6":"fdfe:dcba:9876::1","inet6Prefix":126,"dnsServer":"198.18.0.2",
//  "mtu":1500,"tailscaleProxies":["TAILSCALE"]}
char *miho_extract_tun_settings(const char *yaml_text);

// Start Mihomo core inside PacketTunnelProvider using a dup()'d utun file descriptor.
// Returns JSON {"ok":true} or {"ok":false,"error":"..."}.
char *miho_start(
    const char *home_dir,
    const char *yaml_text,
    int32_t tun_fd,
    int32_t mtu,
    int64_t mem_limit_bytes
);

// Gracefully stop Mihomo core and release TUN/Tailscale resources.
void miho_stop(void);

// Hot-reload Mihomo YAML while keeping the active utun descriptor.
// Returns JSON {"ok":true} or {"ok":false,"error":"..."}.
char *miho_reload(const char *yaml_text);

// Notify Mihomo core after an iOS NWPathMonitor default-route / interface change.
void miho_notify_network_change(void);

// Unified JSON RPC handler for in-process IPC from the main SwiftUI app.
// Request JSON: {"action":"status|proxies|select|delay|mode|logs|connections|gc", ...}
// Response JSON: {"ok":true, ...} or {"ok":false,"error":"..."}
char *miho_handle_ipc(const char *request_json);

#ifdef __cplusplus
}
#endif

#endif // MIHO_CORE_H
