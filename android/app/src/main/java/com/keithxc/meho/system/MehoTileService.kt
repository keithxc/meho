package com.keithxc.meho.system

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.keithxc.meho.core.MehoController
import com.keithxc.meho.core.MehoStorage
import com.keithxc.meho.core.MehoVpnService
import com.keithxc.meho.ui.MainActivity

/**
 * Android Quick Settings Tile matching iOS Control Center VPN toggle.
 */
class MehoTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        syncTileVisual()
    }

    override fun onClick() {
        super.onClick()
        val state = MehoVpnService.currentState
        if (state == MehoVpnService.State.CONNECTED || state == MehoVpnService.State.CONNECTING) {
            MehoVpnService.stopService(applicationContext)
        } else {
            val storage = MehoStorage(applicationContext)
            val restored = storage.loadPlaneState().restoredLastActive()
            storage.savePlaneState(restored)
            val prep = VpnService.prepare(applicationContext)
            if (prep != null) {
                val open = Intent(applicationContext, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra(MainActivity.EXTRA_AUTO_CONNECT, true)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    val pi = android.app.PendingIntent.getActivity(
                        this,
                        101,
                        open,
                        android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT
                    )
                    startActivityAndCollapse(pi)
                } else {
                    @Suppress("DEPRECATION")
                    startActivityAndCollapse(open)
                }
            } else {
                MehoVpnService.startService(applicationContext)
            }
        }
        syncTileVisual()
    }

    private fun syncTileVisual() {
        val tile = qsTile ?: return
        val state = MehoVpnService.currentState
        val snap = MehoStorage(applicationContext).loadWidgetSnapshot()
        tile.label = "Meho"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = when (state) {
                MehoVpnService.State.CONNECTED -> when {
                    snap.proxyEnabled && snap.tailnetEnabled -> "Proxy · Tailnet"
                    !snap.proxyEnabled && snap.tailnetEnabled -> "Tailnet · Split"
                    snap.proxyEnabled && !snap.tailnetEnabled -> "Proxy · ${snap.routingMode.title}"
                    else -> "${snap.routingMode.title} · ${snap.countryCode}"
                }
                MehoVpnService.State.CONNECTING -> "Connecting…"
                MehoVpnService.State.DISCONNECTING -> "Disconnecting…"
                MehoVpnService.State.DISCONNECTED -> "Off"
            }
        }
        tile.state = when (state) {
            MehoVpnService.State.CONNECTED, MehoVpnService.State.CONNECTING -> Tile.STATE_ACTIVE
            else -> Tile.STATE_INACTIVE
        }
        tile.updateTile()
    }

    companion object {
        fun requestTileSync(context: Context) {
            runCatching {
                requestListeningState(context, ComponentName(context, MehoTileService::class.java))
            }
        }
    }
}
