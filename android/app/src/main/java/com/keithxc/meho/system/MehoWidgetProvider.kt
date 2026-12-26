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
import com.keithxc.meho.ui.MainActivity

/**
 * Home Screen Dashboard Widget matching iOS MehoDashboardWidget:
 * Warm Paper / Obsidian Dark hairline instrument panel with friendly labels only
 * (zero raw IPs, domains, ports, or keys) plus one-tap VPN toggle and mode cycle.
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
            ACTION_TOGGLE_VPN -> {
                val state = MehoVpnService.currentState
                if (state == MehoVpnService.State.CONNECTED || state == MehoVpnService.State.CONNECTING) {
                    MehoVpnService.stopService(context)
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

            ACTION_CYCLE_MODE -> {
                val controller = MehoController.getInstance(context)
                if (MehoVpnService.currentState == MehoVpnService.State.CONNECTED) {
                    val next = controller.tunnelStatus.routingMode.next()
                    controller.setMode(next)
                }
                requestWidgetUpdate(context)
            }
        }
    }

    companion object {
        const val ACTION_TOGGLE_VPN = "com.keithxc.meho.action.WIDGET_TOGGLE_VPN"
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

        private fun buildRemoteViews(context: Context, snap: com.keithxc.meho.core.MehoWidgetSnapshot): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_meho_dashboard)
            val openApp = PendingIntent.getActivity(
                context,
                200,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_root, openApp)

            val togglePi = PendingIntent.getBroadcast(
                context,
                201,
                Intent(context, MehoWidgetProvider::class.java).setAction(ACTION_TOGGLE_VPN),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_btn_power, togglePi)

            val modePi = PendingIntent.getBroadcast(
                context,
                202,
                Intent(context, MehoWidgetProvider::class.java).setAction(ACTION_CYCLE_MODE),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            views.setOnClickPendingIntent(R.id.widget_btn_mode, modePi)

            val accent = context.getColor(R.color.widget_accent)
            val ink = context.getColor(R.color.widget_ink)
            val secondary = context.getColor(R.color.widget_secondary)

            views.setTextColor(R.id.widget_dot, if (snap.connected) accent else secondary)
            views.setTextViewText(R.id.widget_country, snap.countryCode)
            views.setTextViewText(R.id.widget_status, snap.statusText)
            views.setTextViewText(
                R.id.widget_meta,
                if (snap.connected) {
                    "${MehoFormat.uptime(snap.uptimeSeconds)} · ${snap.connectionsCount} conns"
                } else {
                    "VLESS + Tailnet"
                }
            )

            views.setTextViewText(R.id.widget_btn_power, if (snap.connected) "⏻ On" else "⏻ Off")
            views.setInt(
                R.id.widget_btn_power,
                "setBackgroundResource",
                if (snap.connected) R.drawable.bg_widget_pill_on else R.drawable.bg_widget_pill_off
            )
            views.setTextColor(R.id.widget_btn_power, if (snap.connected) accent else ink)

            views.setTextViewText(R.id.widget_btn_mode, snap.routingMode.title)

            views.setTextViewText(R.id.widget_proxy_name, snap.activeProxyName)
            views.setTextViewText(
                R.id.widget_proxy_delay,
                delayShort(snap.connected, snap.activeProxyDelayMs)
            )
            views.setTextViewText(R.id.widget_ts_name, snap.tailscaleHostname)
            views.setTextViewText(
                R.id.widget_ts_delay,
                delayShort(snap.connected, snap.tailscaleDelayMs)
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

        private fun delayShort(connected: Boolean, ms: Int): String =
            if (connected && ms in 1..65534) "${ms}ms" else "—"
    }
}
