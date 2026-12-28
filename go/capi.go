package main

/*
#include <stdlib.h>
#include <stdint.h>
*/
import "C"
import (
	"unsafe"

	MC "github.com/metacubex/mihomo/constant"
)

//export meho_free_string
func meho_free_string(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

//export meho_version
func meho_version() *C.char {
	return C.CString(marshalJSON(map[string]any{
		"ok":      true,
		"core":    "meho",
		"version": mehoAppVersion,
		"mihomo":  MC.Version,
	}))
}

//export meho_extract_tun_settings
func meho_extract_tun_settings(yamlText *C.char) *C.char {
	return meho_extract_tun_settings_ex(yamlText, 1, 1)
}

//export meho_extract_tun_settings_ex
func meho_extract_tun_settings_ex(yamlText *C.char, proxyEnabled C.int32_t, tailnetEnabled C.int32_t) *C.char {
	raw := C.GoString(yamlText)
	info, err := ExtractTunSettingsWithPlanes([]byte(raw), PlaneConfig{
		ProxyEnabled:   proxyEnabled != 0,
		TailnetEnabled: tailnetEnabled != 0,
	})
	if err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(info))
}

//export meho_start
func meho_start(homeDir *C.char, yamlText *C.char, tunFD C.int32_t, mtu C.int32_t, memLimitBytes C.int64_t) *C.char {
	return meho_start_ex(homeDir, yamlText, tunFD, mtu, memLimitBytes, 1, 1)
}

//export meho_start_ex
func meho_start_ex(
	homeDir *C.char,
	yamlText *C.char,
	tunFD C.int32_t,
	mtu C.int32_t,
	memLimitBytes C.int64_t,
	proxyEnabled C.int32_t,
	tailnetEnabled C.int32_t,
) *C.char {
	err := globalEngine.StartWithPlanes(
		C.GoString(homeDir),
		[]byte(C.GoString(yamlText)),
		int32(tunFD),
		int32(mtu),
		int64(memLimitBytes),
		PlaneConfig{
			ProxyEnabled:   proxyEnabled != 0,
			TailnetEnabled: tailnetEnabled != 0,
		},
	)
	if err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(map[string]any{"ok": true}))
}

//export meho_stop
func meho_stop() {
	globalEngine.Stop()
}

//export meho_reload
func meho_reload(yamlText *C.char) *C.char {
	if err := globalEngine.Reload([]byte(C.GoString(yamlText))); err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(map[string]any{"ok": true}))
}

//export meho_reload_ex
func meho_reload_ex(yamlText *C.char, proxyEnabled C.int32_t, tailnetEnabled C.int32_t) *C.char {
	err := globalEngine.ReloadWithPlanes([]byte(C.GoString(yamlText)), PlaneConfig{
		ProxyEnabled:   proxyEnabled != 0,
		TailnetEnabled: tailnetEnabled != 0,
	})
	if err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(map[string]any{"ok": true}))
}

//export meho_notify_network_change
func meho_notify_network_change() {
	globalEngine.NotifyNetworkChange()
}

//export meho_handle_ipc
func meho_handle_ipc(requestJSON *C.char) *C.char {
	resp := handleIPCJSON(C.GoString(requestJSON))
	return C.CString(resp)
}

func main() {}
