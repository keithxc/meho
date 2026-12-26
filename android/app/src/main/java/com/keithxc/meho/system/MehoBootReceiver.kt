package com.keithxc.meho.system

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.VpnService
import com.keithxc.meho.core.MehoStorage
import com.keithxc.meho.core.MehoVpnService

class MehoBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val storage = MehoStorage(context)
        if (!storage.loadAutoReconnect()) return
        if (VpnService.prepare(context) == null) {
            MehoVpnService.startService(context)
        }
    }
}
