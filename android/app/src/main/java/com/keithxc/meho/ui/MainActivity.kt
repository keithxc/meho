package com.keithxc.meho.ui

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.VpnService
import android.os.Build
import android.os.Bundle
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.keithxc.meho.core.EditableTailscaleNode
import com.keithxc.meho.core.EditableVLESSNode
import com.keithxc.meho.core.MehoController

class MainActivity : Activity(), MehoWorkspaceView.Callbacks {

    private lateinit var controller: MehoController
    private lateinit var theme: MehoTheme
    private lateinit var workspace: MehoWorkspaceView

    private val controllerListener: () -> Unit = {
        workspace.render()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)

        controller = MehoController.getInstance(applicationContext)
        theme = MehoTheme(this)
        workspace = MehoWorkspaceView(this, theme, controller, this)
        setContentView(workspace)

        WindowCompat.getInsetsController(window, workspace).apply {
            isAppearanceLightStatusBars = !theme.isDark
            isAppearanceLightNavigationBars = !theme.isDark
        }

        ViewCompat.setOnApplyWindowInsetsListener(workspace) { _, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            workspace.applySystemBarInsets(bars.top, bars.bottom)
            insets
        }

        controller.reloadConfigFromDisk()
        workspace.render(forceAll = true)

        if (intent?.getBooleanExtra(EXTRA_AUTO_CONNECT, false) == true && !controller.isConnected) {
            onToggleVpn()
        }
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent?.getBooleanExtra(EXTRA_AUTO_CONNECT, false) == true && !controller.isConnected) {
            onToggleVpn()
        }
    }

    override fun onStart() {
        super.onStart()
        controller.addListener(controllerListener)
        controller.reloadConfigFromDisk()
        controller.startPolling()
        workspace.render(forceAll = true)
    }

    override fun onStop() {
        controller.stopPolling()
        controller.removeListener(controllerListener)
        // Auto re-mask sensitive network info whenever leaving the app (Nib privacy parity).
        controller.privacy.hide()
        super.onStop()
    }

    override fun onToggleVpn() {
        if (controller.isConnected || controller.isTransitioning) {
            controller.stopVpnService()
            return
        }
        requestNotificationsPermissionIfNeeded()
        val prep = VpnService.prepare(this)
        if (prep != null) {
            startActivityForResult(prep, REQ_VPN_PERMISSION)
        } else {
            controller.startVpnService()
        }
    }

    override fun onAddVless() {
        MehoEditorDialogs.showVlessEditor(this, theme, controller, existing = null)
    }

    override fun onEditVless(node: EditableVLESSNode) {
        MehoEditorDialogs.showVlessEditor(this, theme, controller, existing = node)
    }

    override fun onEditTailscale() {
        val initial = controller.editableTailscaleNode ?: EditableTailscaleNode()
        MehoEditorDialogs.showTailscaleEditor(this, theme, controller, initial)
    }

    override fun onImportYamlFile() {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(intent, REQ_IMPORT_YAML)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_VPN_PERMISSION -> {
                if (resultCode == RESULT_OK) {
                    controller.startVpnService()
                } else {
                    controller.errorBanner = "VPN permission declined"
                    workspace.render()
                }
            }

            REQ_IMPORT_YAML -> {
                val uri = data?.data ?: return
                if (resultCode != RESULT_OK) return
                runCatching {
                    contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
                }.onSuccess { body ->
                    if (!body.isNullOrEmpty()) {
                        controller.updateDraftConfig(body)
                        controller.syncParsedConfigState()
                        controller.noticeBanner = "Imported YAML — tap Save to apply"
                        workspace.render(forceAll = true)
                    }
                }.onFailure { err ->
                    controller.errorBanner = "Read file failed: ${err.message}"
                    workspace.render()
                }
            }
        }
    }

    private fun requestNotificationsPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFICATIONS)
            }
        }
    }

    companion object {
        const val EXTRA_AUTO_CONNECT = "com.keithxc.meho.extra.AUTO_CONNECT"
        private const val REQ_VPN_PERMISSION = 1001
        private const val REQ_IMPORT_YAML = 1002
        private const val REQ_NOTIFICATIONS = 1003
    }
}
