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

//export miho_free_string
func miho_free_string(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

//export miho_version
func miho_version() *C.char {
	return C.CString(marshalJSON(map[string]any{
		"ok":      true,
		"core":    "miho",
		"version": mihoAppVersion,
		"mihomo":  MC.Version,
	}))
}

//export miho_extract_tun_settings
func miho_extract_tun_settings(yamlText *C.char) *C.char {
	raw := C.GoString(yamlText)
	info, err := ExtractTunSettings([]byte(raw))
	if err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(info))
}

//export miho_start
func miho_start(homeDir *C.char, yamlText *C.char, tunFD C.int32_t, mtu C.int32_t, memLimitBytes C.int64_t) *C.char {
	err := globalEngine.Start(
		C.GoString(homeDir),
		[]byte(C.GoString(yamlText)),
		int32(tunFD),
		int32(mtu),
		int64(memLimitBytes),
	)
	if err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(map[string]any{"ok": true}))
}

//export miho_stop
func miho_stop() {
	globalEngine.Stop()
}

//export miho_reload
func miho_reload(yamlText *C.char) *C.char {
	if err := globalEngine.Reload([]byte(C.GoString(yamlText))); err != nil {
		return C.CString(marshalError(err.Error()))
	}
	return C.CString(marshalJSON(map[string]any{"ok": true}))
}

//export miho_notify_network_change
func miho_notify_network_change() {
	globalEngine.NotifyNetworkChange()
}

//export miho_handle_ipc
func miho_handle_ipc(requestJSON *C.char) *C.char {
	resp := handleIPCJSON(C.GoString(requestJSON))
	return C.CString(resp)
}

func main() {}
