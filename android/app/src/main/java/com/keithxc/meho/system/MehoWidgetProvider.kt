package com.keithxc.meho.system

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.VpnService
import android.widget.RemoteViews
import com.keithxc.meho.R
import com.keithxc.meho.core.MehoController
import com.keithxc.meho.core.MehoFormat
import com.keithxc.meho.core.MehoStorage
import com.keithxc.meho.core.MehoVpnService
import com.keithxc.meho.core.MehoWidgetSnapshot
import com.keithxc.meho.ui.MainActivity

/**
 * Home Screen Dashboard Widget matching iOS MehoDashboardWidget:
 * Warm Paper / Obsidian Dark hairline instrument panel with independent Proxy & Tailnet
 * dual-plane status + one-tap toggles, and zero raw IPs, domains, ports, or keys.
 */
class MehoWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val snap = MehoStorage(context).loadWidgetSnapshot()
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildRemoteViews(context, snap))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_TOGGLE_PROXY -> togglePlane(context, toggleProxy = true)
            ACTION_TOGGLE_TAILNET -> togglePlane(context, toggleProxy = false)
            ACTION_TOGGLE_VPN -> toggleOverall(context)
            ACTION_CYCLE_MODE -> {
                val controller = MehoController.getInstance(context)
                if (MehoVpnService.currentState == MehoVpnService.State.CONNECTED && controller.isProxyActive) {
                    controller.setMode(controller.tunnelStatus.routingMode.next())
                }
                requestWidgetUpdate(context)
            }
        }
    }

    private fun togglePlane(context: Context, toggleProxy: Boolean) {
        val storage = MehoStorage(context)
        val state = MehoVpnService.currentState
        val active = state == MehoVpnService.State.CONNECTED || state == MehoVpnService.State.CONNECTING
        val current = storage.loadPlaneState()
        val curProxy = active && current.proxyEnabled
        val curTailnet = active && current.tailnetEnabled
        val nextProxy = if (toggleProxy) !curProxy else curProxy
        val nextTailnet = if (!toggleProxy) !curTailnet else curTailnet

        val next = current.withPlanes(nextProxy, nextTailnet)
        storage.savePlaneState(next)
        applyPlanesFromWidget(context, next)
    }

    private fun toggleOverall(context: Context) {
        val storage = MehoStorage(context)
        val state = MehoVpnService.currentState
        if (state == MehoVpnService.State.CONNECTED || state == MehoVpnService.State.CONNECTING) {
            MehoVpnService.stopService(context)
        } else {
            val next = storage.loadPlaneState().restoredLastActive()
            storage.savePlaneState(next)
            applyPlanesFromWidget(context, next)
        }
        requestWidgetUpdate(context)
    }

    private fun applyPlanesFromWidget(context: Context, next: com.keithxc.meho.core.MehoPlaneState) {
        val state = MehoVpnService.currentState
        if (!next.isAnyEnabled) {
            MehoVpnService.stopService(context)
        } else if (state == MehoVpnService.State.CONNECTED) {
            MehoVpnService.reloadService(context)
        } else {
            val prep = VpnService.prepare(context)
            if (prep != null) {
                context.startActivity(
                    Intent(context, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        .putExtra(MainActivity.EXTRA_AUTO_CONNECT, true)
                )
            } else {
                MehoVpnService.startService(context)
            }
        }
        requestWidgetUpdate(context)
    }

    companion object {
        const val ACTION_TOGGLE_VPN = "com.keithxc.meho.action.WIDGET_TOGGLE_VPN"
        const val ACTION_TOGGLE_PROXY = "com.keithxc.meho.action.WIDGET_TOGGLE_PROXY"
        const val ACTION_TOGGLE_TAILNET = "com.keithxc.meho.action.WIDGET_TOGGLE_TAILNET"
        const val ACTION_CYCLE_MODE = "com.keithxc.meho.action.WIDGET_CYCLE_MODE"

        fun requestWidgetUpdate(context: Context) {
            val mgr = AppWidgetManager.getInstance(context) ?: return
            val cn = ComponentName(context, MehoWidgetProvider::class.java)
            val ids = mgr.getAppWidgetIds(cn)
            if (ids.isEmpty()) return
            val snap = MehoStorage(context).loadWidgetSnapshot()
            for (id in ids) {
                mgr.updateAppWidget(id, buildRemoteViews(context, snap))
            }
        }

        private fun buildRemoteViews(context: Context, snap: MehoWidgetSnapshot): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_meho_dashboard)
            val openApp = PendingIntent.getActivity(
                context,
                200,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_root, openApp)

            val proxyPi = PendingIntent.getBroadcast(
                context,
                203,
                Intent(context, MehoWidgetProvider::class.java).setAction(ACTION_TOGGLE_PROXY),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_btn_proxy, proxyPi)

            val tailnetPi = PendingIntent.getBroadcast(
                context,
                204,
                Intent(context, MehoWidgetProvider::class.java).setAction(ACTION_TOGGLE_TAILNET),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_btn_tailnet, tailnetPi)

            val accent = context.getColor(R.color.widget_accent)
            val ink = context.getColor(R.color.widget_ink)
            val secondary = context.getColor(R.color.widget_secondary)

            views.setTextColor(R.id.widget_dot, if (snap.connected) accent else secondary)
            views.setTextViewText(R.id.widget_country, if (snap.splitTunnel) "SPLIT" else snap.countryCode)
            views.setTextViewText(R.id.widget_status, snap.statusText)
            views.setTextViewText(
                R.id.widget_meta,
                if (snap.connected) {
                    val modeTag = if (snap.splitTunnel) "Split" else snap.routingMode.title
                    "$modeTag · ${MehoFormat.uptime(snap.uptimeSeconds)}"
                } else {
                    "Proxy · Tailnet"
                }
            )

            views.setTextViewText(R.id.widget_btn_proxy, if (snap.proxyEnabled) "● Proxy" else "○ Proxy")
            views.setInt(
                R.id.widget_btn_proxy,
                "setBackgroundResource",
                if (snap.proxyEnabled) R.drawable.bg_widget_pill_on else R.drawable.bg_widget_pill_off
            )
            views.setTextColor(R.id.widget_btn_proxy, if (snap.proxyEnabled) accent else secondary)

            views.setTextViewText(R.id.widget_btn_tailnet, if (snap.tailnetEnabled) "● Tailnet" else "○ Tailnet")
            views.setInt(
                R.id.widget_btn_tailnet,
                "setBackgroundResource",
                if (snap.tailnetEnabled) R.drawable.bg_widget_pill_on else R.drawable.bg_widget_pill_off
            )
            views.setTextColor(R.id.widget_btn_tailnet, if (snap.tailnetEnabled) accent else secondary)

            views.setTextColor(R.id.widget_proxy_dot, if (snap.proxyEnabled) accent else secondary)
            views.setTextViewText(R.id.widget_proxy_name, snap.activeProxyName)
            views.setTextColor(R.id.widget_proxy_name, if (snap.proxyEnabled) ink else secondary)
            views.setTextViewText(
                R.id.widget_proxy_delay,
                if (snap.proxyEnabled) delayShort(true, snap.activeProxyDelayMs) else if (snap.connected) "Off" else "—"
            )

            views.setTextColor(R.id.widget_ts_dot, if (snap.tailnetEnabled) accent else secondary)
            views.setTextViewText(R.id.widget_ts_name, snap.tailscaleHostname)
            views.setTextColor(R.id.widget_ts_name, if (snap.tailnetEnabled) ink else secondary)
            views.setTextViewText(
                R.id.widget_ts_delay,
                if (snap.tailnetEnabled) delayShort(true, snap.tailscaleDelayMs) else if (snap.connected) "Off" else "—"
            )

            views.setTextViewText(
                R.id.widget_speed,
                "↓ ${MehoFormat.speed(snap.downSpeed)}   ↑ ${MehoFormat.speed(snap.upSpeed)}"
            )
            views.setTextViewText(
                R.id.widget_mem_text,
                "${MehoFormat.megabytes(snap.memoryBytes)} / 50 MB"
            )
            val progress = if (snap.connected) (snap.memoryRatio * 100.0).toInt().coerceIn(4, 100) else 0
            views.setProgressBar(R.id.widget_mem_bar, 100, progress, false)
            return views
        }

        private fun delayShort(active: Boolean, ms: Int): String =
            if (active && ms in 1..65534) "${ms}ms" else "—"
    }
}
