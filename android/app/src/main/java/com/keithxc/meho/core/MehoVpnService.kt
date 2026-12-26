package com.keithxc.meho.core

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.IpPrefix
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.VpnService
import android.os.Build
import android.os.ParcelFileDescriptor
import com.keithxc.meho.R
import com.keithxc.meho.system.MehoTileService
import com.keithxc.meho.system.MehoWidgetProvider
import com.keithxc.meho.ui.MainActivity
import org.json.JSONObject
import java.net.InetAddress
import java.util.concurrent.Executors

class MehoVpnService : VpnService() {

    enum class State {
        DISCONNECTED,
        CONNECTING,
        CONNECTED,
        DISCONNECTING
    }

    private val executor = Executors.newSingleThreadExecutor()
    @Volatile
    private var tunPfd: ParcelFileDescriptor? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                executor.execute { stopTunnelInternal() }
                return START_NOT_STICKY
            }

            ACTION_RELOAD -> {
                executor.execute { reloadTunnelInternal() }
                return START_STICKY
            }

            else -> {
                startForegroundWithNotification("Connecting…")
                executor.execute { startTunnelInternal() }
                return START_STICKY
            }
        }
    }

    override fun onRevoke() {
        executor.execute { stopTunnelInternal() }
        super.onRevoke()
    }

    override fun onDestroy() {
        executor.execute { stopTunnelInternal() }
        executor.shutdown()
        super.onDestroy()
    }

    private fun startTunnelInternal() {
        if (currentState == State.CONNECTED) {
            reloadTunnelInternal()
            return
        }
        updateState(State.CONNECTING, null)

        val storage = MehoStorage(applicationContext)
        val yaml = storage.loadConfig()
        val homeDir = storage.homeDir.absolutePath

        try {
            MehoCoreBridge.ensureLoaded()
            val tunJson = MehoCoreBridge.nativeExtractTunSettings(yaml)
            val tun = TunSettingsResponse.fromJson(tunJson)
            if (!tun.ok) {
                failStart(tun.error ?: "Invalid config.yaml")
                return
            }

            val builder = Builder()
                .setSession("Meho")
                .setMtu(tun.mtu)
                .addAddress(tun.inet4, tun.inet4Prefix)
                .addAddress(tun.inet6, tun.inet6Prefix)
                .addDnsServer(tun.dnsServer)
                .addRoute("0.0.0.0", 0)
                .addRoute("::", 0)
                .setBlocking(false)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                builder.setMetered(false)
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                // Exclude local LAN / loopback / link-local; keep 100.64.0.0/10 & fd7a:115c:a1e0::/48 inside TUN for Tailnet.
                val excluded = listOf(
                    "10.0.0.0" to 8,
                    "172.16.0.0" to 12,
                    "192.168.0.0" to 16,
                    "127.0.0.0" to 8,
                    "169.254.0.0" to 16,
                    "224.0.0.0" to 4,
                    "255.255.255.255" to 32,
                    "::1" to 128,
                    "fe80::" to 10,
                    "ff00::" to 8
                )
                for ((addr, prefix) in excluded) {
                    runCatching {
                        builder.excludeRoute(IpPrefix(InetAddress.getByName(addr), prefix))
                    }
                }
            }

            // Double loop prevention: disallow our own package AND wire VpnService.protect(fd) into Mihomo + Tailscale.
            runCatching { builder.addDisallowedApplication(packageName) }

            val established = builder.establish()
            if (established == null) {
                failStart("VPN permission not granted")
                return
            }
            tunPfd = established

            // Bind VpnService.protect(fd) before starting Go engine so VLESS & Tailscale sockets bypass TUN.
            MehoCoreBridge.nativeBindVpnService(this)

            // Duplicate fd for Go sing-tun ownership while retaining ParcelFileDescriptor for guaranteed kernel teardown.
            val dupFd = ParcelFileDescriptor.dup(established.fileDescriptor).detachFd()
            val startRaw = MehoCoreBridge.nativeStart(
                homeDir = homeDir,
                yamlText = yaml,
                tunFd = dupFd,
                mtu = tun.mtu,
                memLimitBytes = MehoConfig.GO_MEMORY_BUDGET_BYTES
            )
            val startObj = JSONObject(startRaw)
            if (!startObj.optBoolean("ok", false)) {
                MehoCoreBridge.nativeUnbindVpnService()
                runCatching { established.close() }
                tunPfd = null
                failStart(startObj.optString("error", "Core start failed"))
                return
            }

            registerNetworkCallback()
            updateState(State.CONNECTED, null)
            startForegroundWithNotification("Connected · VLESS + Tailnet")
            MehoController.getInstance(applicationContext).onServiceStateChanged(State.CONNECTED)
        } catch (t: Throwable) {
            MehoCoreBridge.nativeUnbindVpnService()
            runCatching { tunPfd?.close() }
            tunPfd = null
            failStart(t.message ?: t.javaClass.simpleName)
        }
    }

    private fun reloadTunnelInternal() {
        if (currentState != State.CONNECTED) return
        try {
            MehoCoreBridge.ensureLoaded()
            val yaml = MehoStorage(applicationContext).loadConfig()
            val raw = MehoCoreBridge.nativeReload(yaml)
            val obj = JSONObject(raw)
            if (!obj.optBoolean("ok", false)) {
                lastError = obj.optString("error", "Reload failed")
            } else {
                lastError = null
            }
            MehoController.getInstance(applicationContext).onServiceStateChanged(currentState)
        } catch (t: Throwable) {
            lastError = t.message
        }
    }

    private fun stopTunnelInternal() {
        if (currentState == State.DISCONNECTED && tunPfd == null) {
            stopSelf()
            return
        }
        updateState(State.DISCONNECTING, null)
        unregisterNetworkCallback()
        runCatching {
            MehoCoreBridge.ensureLoaded()
            MehoCoreBridge.nativeStop()
            MehoCoreBridge.nativeUnbindVpnService()
        }
        runCatching { tunPfd?.close() }
        tunPfd = null
        updateState(State.DISCONNECTED, null)
        MehoController.getInstance(applicationContext).onServiceStateChanged(State.DISCONNECTED)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun failStart(message: String) {
        updateState(State.DISCONNECTED, message)
        MehoController.getInstance(applicationContext).onServiceError(message)
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun registerNetworkCallback() {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        unregisterNetworkCallback()
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (currentState == State.CONNECTED) {
                    runCatching { MehoCoreBridge.nativeNotifyNetworkChange() }
                }
            }

            override fun onLost(network: Network) {
                if (currentState == State.CONNECTED) {
                    runCatching { MehoCoreBridge.nativeNotifyNetworkChange() }
                }
            }
        }
        val req = NetworkRequest.Builder()
            .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .addCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
            .build()
        runCatching {
            cm.registerNetworkCallback(req, cb)
            networkCallback = cb
        }
    }

    private fun unregisterNetworkCallback() {
        val cb = networkCallback ?: return
        networkCallback = null
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return
        runCatching { cm.unregisterNetworkCallback(cb) }
    }

    private fun updateState(state: State, error: String?) {
        currentState = state
        lastError = error
        MehoTileService.requestTileSync(applicationContext)
        MehoWidgetProvider.requestWidgetUpdate(applicationContext)
    }

    private fun startForegroundWithNotification(subtitle: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Meho VPN Tunnel",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Active Mihomo + Tailscale split tunnel"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }

        val openIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, MehoVpnService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )

        val notification = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_qs_meho)
            .setContentTitle("Meho")
            .setContentText(subtitle)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openIntent)
            .addAction(Notification.Action.Builder(null, "Disconnect", stopIntent).build())
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    companion object {
        const val ACTION_START = "com.keithxc.meho.action.START"
        const val ACTION_STOP = "com.keithxc.meho.action.STOP"
        const val ACTION_RELOAD = "com.keithxc.meho.action.RELOAD"
        private const val CHANNEL_ID = "meho_vpn_channel"
        private const val NOTIFICATION_ID = 1001

        @Volatile
        var currentState: State = State.DISCONNECTED
            private set

        @Volatile
        var lastError: String? = null
            private set

        fun startService(context: Context) {
            val intent = Intent(context, MehoVpnService::class.java).setAction(ACTION_START)
            context.startForegroundService(intent)
        }

        fun stopService(context: Context) {
            val intent = Intent(context, MehoVpnService::class.java).setAction(ACTION_STOP)
            context.startService(intent)
        }

        fun reloadService(context: Context) {
            if (currentState != State.CONNECTED) return
            val intent = Intent(context, MehoVpnService::class.java).setAction(ACTION_RELOAD)
            context.startService(intent)
        }
    }
}
