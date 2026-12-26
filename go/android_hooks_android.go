//go:build android

package main

/*
#include <stdint.h>
extern int meho_android_protect_fd(int fd);
*/
import "C"
import (
	"os"
	"syscall"

	"github.com/metacubex/mihomo/component/dialer"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/tailscale/net/netns"
)

func init() {
	// Android SDK 30+ blocks Go net.Interfaces() netlink RTM_GETLINK via SELinux.
	// Mihomo's anet fallback uses RTM_GETADDR + ioctl and powers both Mihomo and Tailscale netmon.
	_ = os.Setenv("FORCE_ANET", "1")
	dns.UpdateSystemDNS([]string{"223.5.5.5", "119.29.29.29"})

	dialer.DefaultSocketHook = func(network, address string, conn syscall.RawConn) error {
		return conn.Control(func(fd uintptr) {
			_ = C.meho_android_protect_fd(C.int(fd))
		})
	}

	netns.SetAndroidProtectFunc(func(fd int) error {
		_ = C.meho_android_protect_fd(C.int(fd))
		return nil
	})
}

func preparePlatformTunFD(fd int32) {
	if fd > 0 {
		_ = syscall.SetNonblock(int(fd), true)
	}
}

func closePlatformTunFDOnEarlyError(fd int32) {
	if fd > 0 {
		_ = syscall.Close(int(fd))
	}
}
