package com.keithxc.meho.ui

import android.app.AlertDialog
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.InputType
import android.view.Gravity
import android.view.ViewGroup
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.keithxc.meho.core.EditableTailscaleNode
import com.keithxc.meho.core.EditableVLESSNode
import com.keithxc.meho.core.MehoController
import com.keithxc.meho.core.MehoQuickConfig

/**
 * Editorial dialogs for editing VLESS (with vless:// quick parse) and Tailscale / Headscale,
 * honoring privacy masking for existing sensitive fields just like iOS NodeEditorSheets.swift.
 */
object MehoEditorDialogs {

    fun showVlessEditor(
        ctx: Context,
        theme: MehoTheme,
        controller: MehoController,
        existing: EditableVLESSNode?
    ) {
        val isEdit = existing != null
        val priv = controller.privacy
        val maskExisting = isEdit && priv.isMasked
        var node = existing ?: EditableVLESSNode(name = "VLESS-Node")

        val root = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(theme.dp(18f), theme.dp(14f), theme.dp(18f), theme.dp(10f))
            setBackgroundColor(theme.popoverSurface)
        }

        val uriEdit = makeEdit(ctx, theme, "", "Paste vless://uuid@host:443?security=reality&...", mono = true)
        val parseErr = TextView(ctx).apply {
            MehoTheme.sp(this, 11.5f)
            setTextColor(theme.crimson)
            visibility = android.view.View.GONE
        }

        val nameEdit = makeEdit(ctx, theme, node.name, "Node Name")
        val serverEdit = makeEdit(ctx, theme, node.server, "Server IP or Domain")
        val portEdit = makeEdit(ctx, theme, node.port.toString(), "443", numeric = true)
        val uuidEdit = makeEdit(ctx, theme, node.uuid, "UUID", mono = true)
        val sniEdit = makeEdit(ctx, theme, node.serverName, "SNI (e.g. swdist.apple.com)")
        val fpEdit = makeEdit(ctx, theme, node.fingerprint, "Fingerprint (chrome / safari)")
        val pbkEdit = makeEdit(ctx, theme, node.publicKey, "REALITY Public Key (pbk)", mono = true)
        val sidEdit = makeEdit(ctx, theme, node.shortID, "Short ID (sid)", mono = true)
        val flowEdit = makeEdit(ctx, theme, node.flow, "Flow (xtls-rprx-vision)")
        var security = node.security
        var mlkem = node.supportMLKEM768

        fun fillFromUri(raw: String) {
            try {
                val parsed = MehoQuickConfig.parseVLESS(raw)
                val filled = EditableVLESSNode.fromParsed(parsed, node.originalName)
                node = filled
                nameEdit.setText(filled.name)
                serverEdit.setText(filled.server)
                portEdit.setText(filled.port.toString())
                uuidEdit.setText(filled.uuid)
                sniEdit.setText(filled.serverName)
                fpEdit.setText(filled.fingerprint)
                pbkEdit.setText(filled.publicKey)
                sidEdit.setText(filled.shortID)
                flowEdit.setText(filled.flow)
                security = filled.security
                parseErr.visibility = android.view.View.GONE
            } catch (e: Exception) {
                parseErr.text = e.message ?: "Invalid VLESS URI"
                parseErr.visibility = android.view.View.VISIBLE
            }
        }

        // Quick import section
        root.addView(sectionCaption(ctx, theme, "QUICK IMPORT FROM VLESS://"))
        root.addView(uriEdit)
        val pasteRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, theme.dp(4f), 0, theme.dp(8f))
            addView(actionLink(ctx, theme, "Paste & Fill", theme.accent) {
                val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                val clip = cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString()?.trim().orEmpty()
                if (clip.isNotEmpty()) {
                    uriEdit.setText(clip)
                    fillFromUri(clip)
                }
            })
            addView(actionLink(ctx, theme, "Parse", theme.secondary, startDp = 16f) {
                fillFromUri(uriEdit.text.toString())
            })
        }
        root.addView(pasteRow)
        root.addView(parseErr)
        root.addView(theme.makeHairline(ctx))

        root.addView(sectionCaption(ctx, theme, "SERVER & IDENTITY"))
        root.addView(fieldRow(ctx, theme, "Name", nameEdit))
        if (maskExisting) {
            root.addView(maskedRow(ctx, theme, "Server", priv.host(node.server)))
            root.addView(maskedRow(ctx, theme, "Port", priv.port(node.port)))
            root.addView(maskedRow(ctx, theme, "UUID", priv.secret(node.uuid)))
        } else {
            root.addView(fieldRow(ctx, theme, "Server", serverEdit))
            root.addView(fieldRow(ctx, theme, "Port", portEdit))
            root.addView(fieldRow(ctx, theme, "UUID", uuidEdit))
        }
        root.addView(theme.makeHairline(ctx))

        root.addView(sectionCaption(ctx, theme, "REALITY / TLS"))
        val secRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(0, theme.dp(4f), 0, theme.dp(6f))
        }
        val secLabels = listOf("reality" to "REALITY", "tls" to "TLS", "none" to "None")
        val secViews = mutableListOf<Pair<String, TextView>>()
        fun refreshSec() {
            for ((tag, tv) in secViews) {
                val sel = tag == security
                tv.setTextColor(if (sel) theme.accent else theme.secondary)
                tv.background = GradientDrawable().apply {
                    setColor(if (sel) MehoTheme.withAlpha(theme.accent, 0.16f) else theme.subtleFill)
                    cornerRadius = theme.dpF(8f)
                    if (sel) setStroke(theme.dp(1f), theme.accent)
                }
            }
        }
        for ((tag, label) in secLabels) {
            val pill = TextView(ctx).apply {
                text = label
                MehoTheme.sp(this, 12f)
                gravity = Gravity.CENTER
                setPadding(theme.dp(12f), theme.dp(6f), theme.dp(12f), theme.dp(6f))
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginEnd = theme.dp(6f)
                }
                setOnClickListener { security = tag; refreshSec() }
            }
            secViews.add(tag to pill)
            secRow.addView(pill)
        }
        refreshSec()
        root.addView(secRow)

        if (maskExisting) {
            root.addView(maskedRow(ctx, theme, "SNI", if (node.serverName.isEmpty()) "—" else priv.domain(node.serverName)))
            root.addView(maskedRow(ctx, theme, "Public Key", if (node.publicKey.isEmpty()) "—" else priv.secret(node.publicKey)))
            root.addView(maskedRow(ctx, theme, "Short ID", if (node.shortID.isEmpty()) "—" else priv.secret(node.shortID)))
        } else {
            root.addView(fieldRow(ctx, theme, "SNI", sniEdit))
            root.addView(fieldRow(ctx, theme, "Fingerprint", fpEdit))
            root.addView(fieldRow(ctx, theme, "Public Key", pbkEdit))
            root.addView(fieldRow(ctx, theme, "Short ID", sidEdit))
            root.addView(fieldRow(ctx, theme, "Flow", flowEdit))
        }

        val mlkemRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(8f), 0, theme.dp(4f))
            addView(TextView(ctx).apply {
                text = "X25519MLKEM768 (Xray 26.9+)"
                MehoTheme.sp(this, 12.5f)
                setTextColor(theme.ink)
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            })
            addView(MehoSwitch(ctx, theme).apply { bind(mlkem) { mlkem = it } })
        }
        root.addView(mlkemRow)

        val scroll = ScrollView(ctx).apply { addView(root) }
        val builder = AlertDialog.Builder(ctx)
            .setTitle(if (isEdit) "Edit VLESS Node" else "Add VLESS Node")
            .setView(scroll)
            .setNegativeButton("Cancel", null)
            .setPositiveButton("Save") { _, _ ->
                val updated = node.copy(
                    name = nameEdit.text.toString().trim().ifEmpty { node.name },
                    server = if (maskExisting) node.server else serverEdit.text.toString().trim(),
                    port = if (maskExisting) node.port else (portEdit.text.toString().toIntOrNull() ?: 443),
                    uuid = if (maskExisting) node.uuid else uuidEdit.text.toString().trim(),
                    security = security,
                    serverName = if (maskExisting) node.serverName else sniEdit.text.toString().trim(),
                    fingerprint = if (maskExisting) node.fingerprint else fpEdit.text.toString().trim(),
                    publicKey = if (maskExisting) node.publicKey else pbkEdit.text.toString().trim(),
                    shortID = if (maskExisting) node.shortID else sidEdit.text.toString().trim(),
                    flow = if (maskExisting) node.flow else flowEdit.text.toString().trim(),
                    supportMLKEM768 = mlkem
                )
                if (updated.name.isNotEmpty() && updated.server.isNotEmpty() && updated.uuid.isNotEmpty()) {
                    controller.saveVLESSNode(updated)
                }
            }
        if (isEdit && existing?.originalName != null) {
            builder.setNeutralButton("Delete") { _, _ ->
                controller.deleteVLESSNode(existing.originalName)
            }
        }
        builder.show()
    }

    fun showTailscaleEditor(
        ctx: Context,
        theme: MehoTheme,
        controller: MehoController,
        initial: EditableTailscaleNode
    ) {
        val priv = controller.privacy
        val masked = priv.isMasked
        var acceptRoutes = initial.acceptRoutes

        val root = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(theme.dp(18f), theme.dp(14f), theme.dp(18f), theme.dp(10f))
            setBackgroundColor(theme.popoverSurface)
        }

        val ctrlEdit = makeEdit(ctx, theme, initial.controlURL, "https://hs.domain:8443 (blank = official)")
        val authEdit = makeEdit(ctx, theme, initial.authKey, "Pre-auth key (optional if saved)", password = true)
        val hostEdit = makeEdit(ctx, theme, initial.hostname, "Device hostname (e.g. android-meho)")
        val domainEdit = makeEdit(ctx, theme, initial.baseDomain, "MagicDNS base domain")
        val exitEdit = makeEdit(ctx, theme, initial.exitNode, "Exit node (optional)")

        root.addView(sectionCaption(ctx, theme, "CONTROL PLANE (HEADSCALE / TAILSCALE)"))
        if (masked && initial.controlURL.isNotEmpty()) {
            root.addView(maskedRow(ctx, theme, "Control URL", priv.url(initial.controlURL)))
        } else {
            root.addView(fieldRow(ctx, theme, "Control URL", ctrlEdit))
        }
        root.addView(fieldRow(ctx, theme, "Pre-auth Key", authEdit))
        root.addView(theme.makeHairline(ctx))

        root.addView(sectionCaption(ctx, theme, "NODE & MAGICDNS"))
        root.addView(fieldRow(ctx, theme, "Hostname", hostEdit))
        if (masked && initial.baseDomain.isNotEmpty()) {
            root.addView(maskedRow(ctx, theme, "MagicDNS", priv.domain(initial.baseDomain)))
        } else {
            root.addView(fieldRow(ctx, theme, "MagicDNS", domainEdit))
        }
        if (masked && initial.exitNode.isNotEmpty()) {
            root.addView(maskedRow(ctx, theme, "Exit Node", priv.host(initial.exitNode)))
        } else {
            root.addView(fieldRow(ctx, theme, "Exit Node", exitEdit))
        }

        val routeRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(8f), 0, theme.dp(6f))
            addView(TextView(ctx).apply {
                text = "Accept Subnet Routes"
                MehoTheme.sp(this, 12.5f)
                setTextColor(theme.ink)
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            })
            addView(MehoSwitch(ctx, theme).apply { bind(acceptRoutes) { acceptRoutes = it } })
        }
        root.addView(routeRow)

        val scroll = ScrollView(ctx).apply { addView(root) }
        AlertDialog.Builder(ctx)
            .setTitle("Tailscale / Headscale")
            .setView(scroll)
            .setNegativeButton("Cancel", null)
            .setNeutralButton("Reset Keys") { _, _ ->
                controller.resetTailscaleState()
            }
            .setPositiveButton("Save") { _, _ ->
                val updated = initial.copy(
                    controlURL = if (masked && initial.controlURL.isNotEmpty()) initial.controlURL else ctrlEdit.text.toString().trim(),
                    authKey = authEdit.text.toString().trim(),
                    hostname = hostEdit.text.toString().trim().ifEmpty { "android-meho" },
                    baseDomain = if (masked && initial.baseDomain.isNotEmpty()) initial.baseDomain else domainEdit.text.toString().trim(),
                    exitNode = if (masked && initial.exitNode.isNotEmpty()) initial.exitNode else exitEdit.text.toString().trim(),
                    acceptRoutes = acceptRoutes
                )
                controller.saveTailscaleNode(updated)
            }
            .show()
    }

    private fun sectionCaption(ctx: Context, theme: MehoTheme, text: String): TextView = TextView(ctx).apply {
        this.text = text
        MehoTheme.sp(this, 10f)
        typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        letterSpacing = 0.05f
        setTextColor(theme.secondary)
        setPadding(0, theme.dp(8f), 0, theme.dp(4f))
    }

    private fun makeEdit(
        ctx: Context,
        theme: MehoTheme,
        value: String,
        hintText: String,
        mono: Boolean = false,
        numeric: Boolean = false,
        password: Boolean = false
    ): EditText = EditText(ctx).apply {
        setText(value)
        hint = hintText
        setHintTextColor(theme.secondaryDim)
        setTextColor(theme.ink)
        MehoTheme.sp(this, 13f)
        if (mono) typeface = Typeface.MONOSPACE
        inputType = when {
            numeric -> InputType.TYPE_CLASS_NUMBER
            password -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            else -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        }
    }

    private fun fieldRow(ctx: Context, theme: MehoTheme, label: String, edit: EditText): LinearLayout =
        LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, theme.dp(2f), 0, theme.dp(2f))
            addView(TextView(ctx).apply {
                text = label
                MehoTheme.sp(this, 11f)
                setTextColor(theme.secondary)
            })
            addView(edit)
        }

    private fun maskedRow(ctx: Context, theme: MehoTheme, label: String, maskedVal: String): LinearLayout =
        LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(7f), 0, theme.dp(7f))
            addView(TextView(ctx).apply {
                text = label
                MehoTheme.sp(this, 12.5f)
                setTextColor(theme.secondary)
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            })
            addView(TextView(ctx).apply {
                text = maskedVal
                MehoTheme.sp(this, 12.5f)
                typeface = Typeface.MONOSPACE
                setTextColor(theme.ink)
            })
        }

    private fun actionLink(ctx: Context, theme: MehoTheme, label: String, color: Int, startDp: Float = 0f, onClick: () -> Unit): TextView =
        TextView(ctx).apply {
            text = label
            MehoTheme.sp(this, 12.5f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(color)
            setPadding(theme.dp(startDp), theme.dp(4f), theme.dp(4f), theme.dp(4f))
            setOnClickListener { onClick() }
        }
}
