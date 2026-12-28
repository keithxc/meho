package com.keithxc.meho.core

import android.net.VpnService

object MehoCoreBridge {
    @Volatile
    private var loaded = false

    fun ensureLoaded() {
        if (loaded) return
        synchronized(this) {
            if (!loaded) {
                System.loadLibrary("mehocore")
                loaded = true
            }
        }
    }

    external fun nativeBindVpnService(vpnService: VpnService)
    external fun nativeUnbindVpnService()
    external fun nativeVersion(): String
    external fun nativeExtractTunSettings(yamlText: String): String
    external fun nativeExtractTunSettingsEx(
        yamlText: String,
        proxyEnabled: Boolean,
        tailnetEnabled: Boolean
    ): String
    external fun nativeStart(
        homeDir: String,
        yamlText: String,
        tunFd: Int,
        mtu: Int,
        memLimitBytes: Long
    ): String
    external fun nativeStartEx(
        homeDir: String,
        yamlText: String,
        tunFd: Int,
        mtu: Int,
        memLimitBytes: Long,
        proxyEnabled: Boolean,
        tailnetEnabled: Boolean
    ): String
    external fun nativeReload(yamlText: String): String
    external fun nativeReloadEx(
        yamlText: String,
        proxyEnabled: Boolean,
        tailnetEnabled: Boolean
    ): String
    external fun nativeStop()
    external fun nativeNotifyNetworkChange()
    external fun nativeHandleIpc(requestJson: String): String
}
