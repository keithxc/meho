package com.keithxc.meho.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.text.Editable
import android.text.InputType
import android.text.TextUtils
import android.text.TextWatcher
import android.view.Gravity
import android.view.ViewGroup
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.keithxc.meho.core.LogLevelFilter
import com.keithxc.meho.core.MehoController

/**
 * Renders LIVE LOGS and RAW YAML collapsible sections matching iOS InlineLogsConfigView.swift.
 */
class MehoLogsYamlSection(
    private val ctx: Context,
    private val theme: MehoTheme,
    private val controller: MehoController,
    private val onImportYamlFile: () -> Unit,
    private val onRequestFullRender: () -> Unit
) {
    val logsContainer = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }
    val yamlContainer = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }

    private var logsExpanded = false
    private var configExpanded = false
    private var logFilter = LogLevelFilter.ALL
    private var logQuery = ""
    private var importUrlText = ""
    private var suppressYamlWatcher = false

    private var lastLogsKey = ""
    private var lastYamlKey = ""

    fun render(force: Boolean) {
        renderLogs(force)
        renderYaml(force)
    }

    private fun renderLogs(force: Boolean) {
        val priv = controller.privacy
        val filtered = controller.logs.asReversed().filter { entry ->
            val ok = when (logFilter) {
                LogLevelFilter.ALL -> true
                LogLevelFilter.INFO -> entry.level != "debug"
                LogLevelFilter.WARNING -> entry.level == "warning" || entry.level == "error"
                LogLevelFilter.ERROR -> entry.level == "error"
            }
            if (!ok) return@filter false
            val q = logQuery.trim()
            if (q.isEmpty()) true else priv.text(entry.message).contains(q, ignoreCase = true)
        }
        val key = "${filtered.size}|${filtered.firstOrNull()?.id}|$logsExpanded|$logFilter|$logQuery|${priv.isMasked}|${controller.isConnected}"
        if (!force && key == lastLogsKey) return
        lastLogsKey = key

        logsContainer.removeAllViews()

        val trailing = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }

        val filterTrigger = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(theme.dp(3f), 0, theme.dp(4f), 0)
            val tint = if (logFilter == LogLevelFilter.ALL) theme.secondary else theme.accent
            addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.LIST_FILTER, 13f, tint))
            addView(TextView(ctx).apply {
                text = logFilter.title
                MehoTheme.sp(this, 11f)
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                setTextColor(tint)
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                    marginStart = theme.dp(3f)
                }
            })
            setOnClickListener {
                val opts = LogLevelFilter.entries.map { MehoPopoverOption(it, it.title) }
                MehoAnchoredPopover.show(this, theme, "Log Level", options = opts, selection = logFilter) { picked ->
                    logFilter = picked
                    renderLogs(force = true)
                }
            }
        }
        trailing.addView(filterTrigger)

        trailing.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.COPY, 13.5f, theme.secondary, contentDesc = "Copy Logs") {
            val dump = filtered.joinToString("\n") { "[${it.timestamp}] [${it.level.uppercase()}] ${priv.text(it.message)}" }
            val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            cm.setPrimaryClip(ClipData.newPlainText("Meho Logs", dump))
            controller.noticeBanner = if (priv.isMasked) {
                "Copied ${filtered.size} redacted log lines"
            } else {
                "Copied ${filtered.size} log lines"
            }
            onRequestFullRender()
        })

        trailing.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.TRASH_2, 13.5f, theme.secondary, contentDesc = "Clear Logs") {
            controller.clearLogs()
        })

        trailing.addView(
            MehoUiHelpers.iconButton(
                ctx, theme,
                if (logsExpanded) MehoIcon.CHEVRON_UP else MehoIcon.CHEVRON_DOWN,
                14f, theme.accent,
                contentDesc = if (logsExpanded) "Collapse Logs" else "Expand Logs"
            ) {
                logsExpanded = !logsExpanded
                renderLogs(force = true)
            }
        )

        val logsHeader = MehoUiHelpers.sectionHeader(ctx, theme, "LIVE LOGS", filtered.size.toString(), trailing).apply {
            setOnClickListener {
                logsExpanded = !logsExpanded
                renderLogs(force = true)
            }
        }
        logsContainer.addView(logsHeader)
        logsContainer.addView(theme.makeHairline(ctx))

        if (logsExpanded) {
            val searchEdit = EditText(ctx).apply {
                setText(logQuery)
                hint = "Filter logs (Tailscale, DNS, VLESS...)"
                setHintTextColor(theme.secondaryDim)
                setTextColor(theme.ink)
                MehoTheme.sp(this, 12f)
                background = null
                setPadding(0, theme.dp(6f), 0, theme.dp(6f))
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
                addTextChangedListener(object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                    override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                    override fun afterTextChanged(s: Editable?) {
                        logQuery = s?.toString().orEmpty()
                        renderLogs(force = true)
                    }
                })
            }
            logsContainer.addView(searchEdit)
            logsContainer.addView(theme.makeHairline(ctx))
        }

        val slice = filtered.take(if (logsExpanded) 80 else 4)
        if (slice.isEmpty()) {
            logsContainer.addView(TextView(ctx).apply {
                text = if (controller.isConnected) {
                    "No log entries match filter."
                } else {
                    "Connect VPN to stream live Mihomo & Tailscale logs."
                }
                MehoTheme.sp(this, 11.5f)
                setTextColor(theme.secondary)
                setPadding(0, theme.dp(7f), 0, theme.dp(7f))
            })
        } else {
            val logList = LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(0, theme.dp(5f), 0, theme.dp(5f))
                if (!logsExpanded) {
                    setOnClickListener {
                        logsExpanded = true
                        renderLogs(force = true)
                    }
                }
            }
            for (entry in slice) {
                val line = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    setPadding(0, theme.dp(1.5f), 0, theme.dp(1.5f))
                    addView(TextView(ctx).apply {
                        text = entry.timestamp
                        MehoTheme.sp(this, 10f)
                        typeface = Typeface.MONOSPACE
                        setTextColor(theme.secondary)
                        maxLines = 1
                    })
                    addView(TextView(ctx).apply {
                        text = entry.level.take(4).uppercase()
                        MehoTheme.sp(this, 9.5f)
                        typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                        setTextColor(levelColor(entry.level))
                        maxLines = 1
                        layoutParams = LinearLayout.LayoutParams(theme.dp(30f), ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                            marginStart = theme.dp(5f)
                        }
                    })
                    addView(TextView(ctx).apply {
                        text = priv.text(entry.message)
                        MehoTheme.sp(this, 10.5f)
                        typeface = Typeface.MONOSPACE
                        setTextColor(MehoTheme.withAlpha(theme.ink, 0.88f))
                        if (!logsExpanded) {
                            maxLines = 1
                            ellipsize = TextUtils.TruncateAt.END
                        } else {
                            setTextIsSelectable(true)
                        }
                        layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                            marginStart = theme.dp(4f)
                        }
                    })
                }
                logList.addView(line)
            }
            if (logsExpanded) {
                val scroller = ScrollView(ctx).apply {
                    addView(logList)
                    layoutParams = LinearLayout.LayoutParams(
                        ViewGroup.LayoutParams.MATCH_PARENT,
                        theme.dp(260f)
                    )
                }
                logsContainer.addView(scroller)
            } else {
                logsContainer.addView(logList)
            }
        }
        logsContainer.addView(theme.makeHairline(ctx))
    }

    private fun renderYaml(force: Boolean) {
        val priv = controller.privacy
        val lineCount = controller.configText.split('\n').size
        val key = "$lineCount|${controller.configDirty}|$configExpanded|${priv.isMasked}|${controller.isImportingURL}"
        if (!force && key == lastYamlKey) return
        lastYamlKey = key

        yamlContainer.removeAllViews()

        val trailing = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            if (configExpanded) {
                if (priv.isMasked) {
                    addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.EYE, 14f, theme.accent, contentDesc = "Reveal to Edit YAML") {
                        priv.reveal()
                    })
                } else {
                    addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.SAVE, 14f, theme.accent, contentDesc = "Save YAML") {
                        controller.saveAndReload()
                    })
                }
            }
            addView(
                MehoUiHelpers.iconButton(
                    ctx, theme,
                    if (configExpanded) MehoIcon.CHEVRON_UP else MehoIcon.CHEVRON_DOWN,
                    14f, theme.secondary,
                    contentDesc = if (configExpanded) "Hide YAML" else "Show YAML"
                ) {
                    configExpanded = !configExpanded
                    renderYaml(force = true)
                }
            )
        }
        val subtitle = if (controller.configDirty) "Unsaved" else "${lineCount}L"
        val yamlHeader = MehoUiHelpers.sectionHeader(ctx, theme, "RAW YAML", subtitle, trailing).apply {
            setOnClickListener {
                configExpanded = !configExpanded
                renderYaml(force = true)
            }
        }
        yamlContainer.addView(yamlHeader)
        yamlContainer.addView(theme.makeHairline(ctx))

        if (!configExpanded) return

        if (priv.isMasked) {
            val notice = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(9f), 0, theme.dp(9f))
                addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.EYE_OFF, 14f, theme.secondary))
                addView(TextView(ctx).apply {
                    text = "IPs, domains, ports & keys masked · tap eye to edit"
                    MehoTheme.sp(this, 12f)
                    setTextColor(theme.secondary)
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                        marginStart = theme.dp(8f)
                    }
                })
            }
            yamlContainer.addView(notice)
            yamlContainer.addView(theme.makeHairline(ctx))

            val redactedView = TextView(ctx).apply {
                text = priv.yaml(controller.configText)
                MehoTheme.sp(this, 11f)
                typeface = Typeface.MONOSPACE
                setTextColor(MehoTheme.withAlpha(theme.ink, 0.85f))
                setPadding(0, theme.dp(8f), 0, theme.dp(8f))
            }
            yamlContainer.addView(ScrollView(ctx).apply {
                addView(redactedView)
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(260f))
            })
            yamlContainer.addView(theme.makeHairline(ctx))
        } else {
            val importBar = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
            }
            val urlEdit = EditText(ctx).apply {
                setText(importUrlText)
                hint = "Subscription / clash_qr_server URL"
                setHintTextColor(theme.secondaryDim)
                setTextColor(theme.ink)
                MehoTheme.sp(this, 12.5f)
                background = null
                setPadding(0, theme.dp(9f), 0, theme.dp(9f))
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_URI
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                addTextChangedListener(object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                    override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                    override fun afterTextChanged(s: Editable?) { importUrlText = s?.toString().orEmpty() }
                })
            }
            importBar.addView(urlEdit)
            importBar.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.DOWNLOAD, 15f, theme.accent, 30f, 30f, contentDesc = "Fetch URL") {
                controller.importConfigFromURL(importUrlText)
            })
            importBar.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.CLIPBOARD, 14.5f, theme.secondary, 30f, 30f, contentDesc = "Paste YAML") {
                val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                val clip = cm.primaryClip?.getItemAt(0)?.coerceToText(ctx)?.toString().orEmpty()
                if (clip.isNotEmpty()) {
                    controller.updateDraftConfig(clip)
                    controller.syncParsedConfigState()
                    controller.noticeBanner = "Pasted YAML — tap Save to apply"
                    onRequestFullRender()
                }
            })
            importBar.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.FOLDER_OPEN, 14.5f, theme.secondary, 30f, 30f, contentDesc = "Import YAML File", onClick = onImportYamlFile))
            yamlContainer.addView(importBar)
            yamlContainer.addView(theme.makeHairline(ctx))

            val editor = EditText(ctx).apply {
                suppressYamlWatcher = true
                setText(controller.configText)
                suppressYamlWatcher = false
                MehoTheme.sp(this, 11.5f)
                typeface = Typeface.MONOSPACE
                setTextColor(theme.ink)
                setBackgroundColor(Color.TRANSPARENT)
                gravity = Gravity.TOP or Gravity.START
                minLines = 14
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
                setPadding(0, theme.dp(8f), 0, theme.dp(8f))
                addTextChangedListener(object : TextWatcher {
                    override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
                    override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
                    override fun afterTextChanged(s: Editable?) {
                        if (!suppressYamlWatcher) {
                            controller.updateDraftConfig(s?.toString().orEmpty())
                        }
                    }
                })
            }
            yamlContainer.addView(editor)
            yamlContainer.addView(theme.makeHairline(ctx))
        }
    }

    private fun levelColor(level: String): Int = when (level.lowercase()) {
        "error" -> theme.crimson
        "warning" -> theme.amber
        "info" -> theme.accent
        else -> theme.secondary
    }
}
