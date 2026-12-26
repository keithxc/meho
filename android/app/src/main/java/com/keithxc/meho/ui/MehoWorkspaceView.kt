package com.keithxc.meho.ui

import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.keithxc.meho.core.EditableVLESSNode
import com.keithxc.meho.core.MehoConfig
import com.keithxc.meho.core.MehoController
import com.keithxc.meho.core.MehoFormat
import com.keithxc.meho.core.MehoVpnService
import com.keithxc.meho.core.RoutingMode

/**
 * Nib-inspired cardless Japanese-dense single-screen workspace matching iOS MehoHomeView
 * (Warm Paper / Obsidian Dark, 0.5dp hairlines, icon-only telemetry, frosted glass power button).
 */
class MehoWorkspaceView(
    private val ctx: Context,
    private val theme: MehoTheme,
    private val controller: MehoController,
    private val callbacks: Callbacks
) : LinearLayout(ctx) {

    interface Callbacks {
        fun onToggleVpn()
        fun onAddVless()
        fun onEditVless(node: EditableVLESSNode)
        fun onEditTailscale()
        fun onImportYamlFile()
        fun onOpenVpnSettings()
    }

    private val topBarHolder = LinearLayout(ctx)
    private val topDot = MehoDotView(ctx, theme, 6.5f)
    private val topModeRow = LinearLayout(ctx)
    private val topModeIcon = MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.SLIDERS_HORIZONTAL, 14f, theme.secondary, 1.85f)
    private val topModeText = TextView(ctx)
    private val topPrivacySlot = FrameLayout(ctx)
    private val topRefreshSlot = FrameLayout(ctx)

    private val bannerContainer = LinearLayout(ctx)
    private val heroStatusText = TextView(ctx)
    private val heroMetaRow = LinearLayout(ctx)
    private val autoBtnContainer = FrameLayout(ctx)
    private val powerBtn = MehoGlassPowerButton(ctx, theme)

    private val downSpeedTv = TextView(ctx)
    private val downTotalTv = TextView(ctx)
    private val upSpeedTv = TextView(ctx)
    private val upTotalTv = TextView(ctx)
    private val memValueTv = TextView(ctx)
    private val memBar = MehoCapsuleBar(ctx, theme)
    private val gcBtnSlot = FrameLayout(ctx)

    private val nodesRulesSection = MehoNodesRulesSection(
        ctx = ctx,
        theme = theme,
        controller = controller,
        onAddVless = callbacks::onAddVless,
        onEditVless = callbacks::onEditVless,
        onEditTailscale = callbacks::onEditTailscale
    )

    private val logsYamlSection = MehoLogsYamlSection(
        ctx = ctx,
        theme = theme,
        controller = controller,
        onImportYamlFile = callbacks::onImportYamlFile,
        onRequestFullRender = { render(forceAll = true) }
    )

    private val topInsetSpacer = View(ctx)
    private val bottomInsetSpacer = View(ctx)

    init {
        orientation = VERTICAL
        setBackgroundColor(theme.background)
        layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)

        addView(topInsetSpacer, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0))
        buildPinnedTopBar()
        addView(topBarHolder)
        addView(theme.makeHairline(ctx))

        val bodyContent = LinearLayout(ctx).apply {
            orientation = VERTICAL
            setPadding(theme.dp(16f), 0, theme.dp(16f), theme.dp(18f))
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        }

        bannerContainer.orientation = VERTICAL
        bodyContent.addView(bannerContainer)
        bodyContent.addView(buildHeroSection())
        bodyContent.addView(theme.makeHairline(ctx))
        bodyContent.addView(nodesRulesSection.nodesContainer)
        bodyContent.addView(nodesRulesSection.rulesContainer)
        bodyContent.addView(logsYamlSection.logsContainer)
        bodyContent.addView(logsYamlSection.yamlContainer)
        bodyContent.addView(bottomInsetSpacer, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0))

        val scroll = ScrollView(ctx).apply {
            isVerticalScrollBarEnabled = false
            overScrollMode = OVER_SCROLL_IF_CONTENT_SCROLLS
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f)
            addView(bodyContent)
        }
        addView(scroll)
    }

    fun applySystemBarInsets(topPx: Int, bottomPx: Int) {
        topInsetSpacer.layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, topPx)
        bottomInsetSpacer.layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, bottomPx)
    }

    fun render(forceAll: Boolean = false) {
        renderTopBar()
        renderBanners()
        renderHeroAndTelemetry()
        nodesRulesSection.render(forceAll)
        logsYamlSection.render(forceAll)
    }

    private fun buildPinnedTopBar() {
        topBarHolder.apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(theme.dp(16f), theme.dp(4f), theme.dp(12f), theme.dp(4f))
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(42f))
        }

        topBarHolder.addView(topDot, LayoutParams(theme.dp(6.5f), theme.dp(6.5f)).apply {
            marginEnd = theme.dp(6f)
        })

        topBarHolder.addView(TextView(ctx).apply {
            text = "Meho"
            MehoTheme.sp(this, 16f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(theme.ink)
        })

        topBarHolder.addView(View(ctx).apply { layoutParams = LayoutParams(0, 1, 1f) })

        topModeRow.apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(theme.dp(6f), theme.dp(4f), theme.dp(6f), theme.dp(4f))
            addView(topModeIcon, LayoutParams(theme.dp(14f), theme.dp(14f)).apply { marginEnd = theme.dp(4f) })
            addView(topModeText.apply {
                text = "Rule"
                MehoTheme.sp(this, 13.5f)
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                setTextColor(theme.ink)
            })
            addView(
                MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.CHEVRON_DOWN, 11.5f, theme.secondary),
                LayoutParams(theme.dp(11.5f), theme.dp(11.5f)).apply { marginStart = theme.dp(4f) }
            )
            setOnClickListener {
                if (!controller.isConnected) return@setOnClickListener
                val opts = RoutingMode.entries.map { mode ->
                    val icon = when (mode) {
                        RoutingMode.RULE -> MehoIcon.SLIDERS_HORIZONTAL
                        RoutingMode.GLOBAL -> MehoIcon.GLOBE
                        RoutingMode.DIRECT -> MehoIcon.ZAP
                    }
                    MehoPopoverOption(mode, mode.title, mode.subtitle, icon)
                }
                MehoAnchoredPopover.show(
                    anchor = topModeRow,
                    theme = theme,
                    title = "Routing Mode",
                    options = opts,
                    selection = controller.tunnelStatus.routingMode,
                    onSelect = { controller.setMode(it) }
                )
            }
        }
        topBarHolder.addView(topModeRow)
        topBarHolder.addView(topPrivacySlot, LayoutParams(theme.dp(30f), theme.dp(30f)).apply { marginStart = theme.dp(2f) })
        topBarHolder.addView(topRefreshSlot, LayoutParams(theme.dp(30f), theme.dp(30f)).apply { marginStart = theme.dp(2f) })
    }

    private fun buildHeroSection(): LinearLayout {
        val hero = LinearLayout(ctx).apply {
            orientation = VERTICAL
            setPadding(0, theme.dp(8f), 0, theme.dp(8f))
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        }

        val topRow = LinearLayout(ctx).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        }

        val leftCol = LinearLayout(ctx).apply {
            orientation = VERTICAL
            layoutParams = LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
        }
        heroStatusText.apply {
            text = "Disconnected"
            MehoTheme.sp(this, 21f)
            typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
            setTextColor(theme.ink)
            maxLines = 1
        }
        heroMetaRow.apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(2f)
            }
        }
        leftCol.addView(heroStatusText)
        leftCol.addView(heroMetaRow)
        topRow.addView(leftCol)

        autoBtnContainer.layoutParams = LayoutParams(theme.dp(32f), theme.dp(32f)).apply {
            marginEnd = theme.dp(8f)
        }
        autoBtnContainer.setOnClickListener { controller.setAutoReconnect(!controller.autoReconnect) }
        topRow.addView(autoBtnContainer)

        powerBtn.setOnClickListener { callbacks.onToggleVpn() }
        topRow.addView(powerBtn)
        hero.addView(topRow)

        val telemetryRow = LinearLayout(ctx).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(8f)
            }
        }
        telemetryRow.addView(buildTelemetryColumn(MehoIcon.ARROW_DOWN, downSpeedTv, downTotalTv, 0f, 7f))
        telemetryRow.addView(MehoUiHelpers.verticalRule(ctx, theme, 36f))
        telemetryRow.addView(buildTelemetryColumn(MehoIcon.ARROW_UP, upSpeedTv, upTotalTv, 10f, 7f))
        telemetryRow.addView(MehoUiHelpers.verticalRule(ctx, theme, 36f))
        telemetryRow.addView(buildMemoryColumn())

        hero.addView(telemetryRow)
        return hero
    }

    private fun buildTelemetryColumn(
        icon: MehoIcon,
        valueTv: TextView,
        detailTv: TextView,
        padStartDp: Float,
        padEndDp: Float
    ): LinearLayout = LinearLayout(ctx).apply {
        orientation = VERTICAL
        setPadding(theme.dp(padStartDp), 0, theme.dp(padEndDp), 0)
        layoutParams = LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)

        addView(FrameLayout(ctx).apply {
            layoutParams = LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, theme.dp(14f))
            addView(MehoUiHelpers.smallIcon(ctx, theme, icon, 11.5f, theme.secondary, 1.8f))
        })

        valueTv.apply {
            text = "0 B/s"
            MehoTheme.sp(this, 14f)
            typeface = Typeface.MONOSPACE
            setTextColor(theme.ink)
            maxLines = 1
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(2f)
            }
        }
        addView(valueTv)

        detailTv.apply {
            text = "0 B"
            MehoTheme.sp(this, 10.5f)
            setTextColor(theme.secondary)
            maxLines = 1
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(1.5f)
            }
        }
        addView(detailTv)
    }

    private fun buildMemoryColumn(): LinearLayout = LinearLayout(ctx).apply {
        orientation = VERTICAL
        setPadding(theme.dp(10f), 0, 0, 0)
        layoutParams = LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)

        addView(LinearLayout(ctx).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(14f))
            addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.CPU, 11.5f, theme.secondary, 1.8f))
            addView(View(ctx).apply { layoutParams = LayoutParams(0, 1, 1f) })
            addView(gcBtnSlot, LayoutParams(theme.dp(22f), theme.dp(14f)))
        })

        memValueTv.apply {
            text = "0.0 MB"
            MehoTheme.sp(this, 14f)
            typeface = Typeface.MONOSPACE
            setTextColor(theme.ink)
            maxLines = 1
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(2f)
            }
        }
        addView(memValueTv)

        addView(LinearLayout(ctx).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            layoutParams = LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = theme.dp(2f)
            }
            addView(memBar, LayoutParams(0, theme.dp(3f), 1f))
            addView(TextView(ctx).apply {
                text = "/ 50 MB"
                MehoTheme.sp(this, 10.5f)
                typeface = Typeface.MONOSPACE
                setTextColor(theme.secondary)
                maxLines = 1
                layoutParams = LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                    marginStart = theme.dp(5f)
                }
            })
        })
    }

    private fun renderTopBar() {
        val statusColor = when (controller.vpnState) {
            MehoVpnService.State.CONNECTED -> theme.accent
            MehoVpnService.State.CONNECTING, MehoVpnService.State.DISCONNECTING -> theme.amber
            MehoVpnService.State.DISCONNECTED -> theme.dotInactive
        }
        topDot.setDotColor(statusColor)

        val mode = controller.tunnelStatus.routingMode
        val modeIcon = when (mode) {
            RoutingMode.RULE -> MehoIcon.SLIDERS_HORIZONTAL
            RoutingMode.GLOBAL -> MehoIcon.GLOBE
            RoutingMode.DIRECT -> MehoIcon.ZAP
        }
        topModeIcon.setImageDrawable(
            LucideDrawable(modeIcon, theme.dp(14f), if (controller.isConnected) theme.ink else theme.secondary, 1.85f)
        )
        topModeText.text = mode.title
        topModeText.setTextColor(if (controller.isConnected) theme.ink else theme.secondary)
        topModeRow.alpha = if (controller.isConnected) 1f else 0.72f

        topPrivacySlot.removeAllViews()
        val masked = controller.privacy.isMasked
        topPrivacySlot.addView(
            MehoUiHelpers.iconButton(
                ctx, theme,
                icon = if (masked) MehoIcon.EYE_OFF else MehoIcon.EYE,
                iconDp = 15f,
                tint = if (masked) theme.secondary else theme.accent,
                boxWdp = 30f, boxHdp = 30f,
                contentDesc = if (masked) "Show sensitive info" else "Hide sensitive info"
            ) { controller.privacy.toggleReveal() }
        )

        topRefreshSlot.removeAllViews()
        topRefreshSlot.addView(
            MehoUiHelpers.iconButton(
                ctx, theme,
                icon = MehoIcon.REFRESH_CW,
                iconDp = 14.5f,
                tint = if (controller.isConnected) theme.ink else theme.secondaryDim,
                boxWdp = 30f, boxHdp = 30f,
                contentDesc = "Refresh & Ping All",
                enabled = controller.isConnected
            ) {
                controller.refreshAllLiveState()
                controller.testAllNodes()
            }
        )
    }

    private fun renderBanners() {
        bannerContainer.removeAllViews()
        val priv = controller.privacy

        controller.errorBanner?.let { err ->
            val actionLabel = if (err.contains("VPN", ignoreCase = true)) "Settings" else null
            bannerContainer.addView(
                buildBannerRow(
                    MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.ALERT_TRIANGLE, 14f, theme.crimson),
                    priv.text(err),
                    theme.crimson,
                    actionText = actionLabel,
                    onAction = if (actionLabel != null) callbacks::onOpenVpnSettings else null
                ) { controller.errorBanner = null; render() }
            )
            bannerContainer.addView(theme.makeHairline(ctx))
        }

        controller.noticeBanner?.let { notice ->
            val dot = MehoDotView(ctx, theme, 5.5f).apply { setDotColor(theme.accent) }
            bannerContainer.addView(
                buildBannerRow(dot, priv.text(notice), theme.secondary) {
                    controller.noticeBanner = null; render()
                }
            )
            bannerContainer.addView(theme.makeHairline(ctx))
        }

        controller.tailscaleAuthURL?.let { authUrl ->
            val row = LinearLayout(ctx).apply {
                orientation = HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(6f), 0, theme.dp(6f))
            }
            row.addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.LOCK, 14f, theme.accent))
            row.addView(LinearLayout(ctx).apply {
                orientation = VERTICAL
                layoutParams = LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { marginStart = theme.dp(8f) }
                addView(TextView(ctx).apply {
                    text = "Tailscale Authorization"
                    MehoTheme.sp(this, 12f)
                    typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                    setTextColor(theme.ink)
                })
                addView(TextView(ctx).apply {
                    text = priv.url(authUrl)
                    MehoTheme.sp(this, 11f)
                    typeface = Typeface.MONOSPACE
                    setTextColor(theme.secondary)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.MIDDLE
                })
            })
            row.addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.EXTERNAL_LINK, 14f, theme.accent, 28f, 28f, contentDesc = "Open Auth URL") {
                runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(authUrl))) }
            })
            bannerContainer.addView(row)
            bannerContainer.addView(theme.makeHairline(ctx))
        }
    }

    private fun buildBannerRow(
        leading: View,
        text: String,
        textColor: Int,
        actionText: String? = null,
        onAction: (() -> Unit)? = null,
        onDismiss: () -> Unit
    ): LinearLayout =
        LinearLayout(ctx).apply {
            orientation = HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(6f), 0, theme.dp(6f))
            addView(leading)
            addView(TextView(ctx).apply {
                this.text = text
                MehoTheme.sp(this, 12f)
                setTextColor(textColor)
                layoutParams = LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginStart = theme.dp(8f)
                    marginEnd = theme.dp(6f)
                }
            })
            if (actionText != null && onAction != null) {
                addView(TextView(ctx).apply {
                    this.text = actionText
                    MehoTheme.sp(this, 11.5f)
                    typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                    setTextColor(theme.accent)
                    setPadding(theme.dp(6f), theme.dp(4f), theme.dp(6f), theme.dp(4f))
                    setOnClickListener { onAction() }
                })
            }
            addView(MehoUiHelpers.iconButton(ctx, theme, MehoIcon.X, 13f, theme.secondary, 24f, 24f, contentDesc = "Dismiss", onClick = onDismiss))
        }

    private fun renderHeroAndTelemetry() {
        heroStatusText.text = controller.statusLabel
        powerBtn.setPowerState(controller.isConnected, controller.isTransitioning)

        heroMetaRow.removeAllViews()
        heroMetaRow.addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.GLOBE, 10.5f, theme.secondary, 1.8f))
        heroMetaRow.addView(metaLabel(controller.ruleSwitches.countryMode.rawValue.uppercase(), 3f))
        if (controller.isConnected) {
            heroMetaRow.addView(
                MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.CLOCK, 10.5f, theme.secondary, 1.8f),
                LayoutParams(theme.dp(10.5f), theme.dp(10.5f)).apply { marginStart = theme.dp(7f) }
            )
            heroMetaRow.addView(metaLabel(MehoFormat.uptime(controller.tunnelStatus.uptimeSeconds), 3f, mono = true))
            heroMetaRow.addView(
                MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.ARROW_UP_DOWN, 10.5f, theme.secondary, 1.8f),
                LayoutParams(theme.dp(10.5f), theme.dp(10.5f)).apply { marginStart = theme.dp(7f) }
            )
            heroMetaRow.addView(metaLabel(controller.tunnelStatus.connectionsCount.toString(), 2.5f, mono = true))
        } else {
            heroMetaRow.addView(metaLabel("VLESS + Tailnet", 7f))
        }

        autoBtnContainer.removeAllViews()
        val infColor = if (controller.autoReconnect) theme.accent else theme.secondary
        autoBtnContainer.addView(
            MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.INFINITY, 15f, infColor, 1.85f).apply {
                layoutParams = FrameLayout.LayoutParams(theme.dp(15f), theme.dp(15f), Gravity.CENTER)
            }
        )
        if (controller.autoReconnect) {
            autoBtnContainer.addView(MehoDotView(ctx, theme, 4.5f).apply {
                setDotColor(theme.accent)
                layoutParams = FrameLayout.LayoutParams(theme.dp(4.5f), theme.dp(4.5f), Gravity.TOP or Gravity.END).apply {
                    topMargin = theme.dp(5f)
                    marginEnd = theme.dp(4f)
                }
            })
        }

        val st = controller.tunnelStatus
        downSpeedTv.text = MehoFormat.speed(st.downSpeed)
        downTotalTv.text = MehoFormat.bytes(st.downTotal)
        upSpeedTv.text = MehoFormat.speed(st.upSpeed)
        upTotalTv.text = MehoFormat.bytes(st.upTotal)

        val mem = st.goMemoryBytes
        val limit = MehoConfig.MEMORY_GAUGE_LIMIT_BYTES
        val ratio = (mem.toFloat() / limit.toFloat()).coerceIn(0f, 1f)
        val memColor = when {
            ratio > 0.80f -> theme.crimson
            ratio > 0.65f -> theme.amber
            else -> theme.accent
        }
        memValueTv.text = MehoFormat.megabytes(mem)
        memBar.update(ratio, memColor, controller.isConnected)

        gcBtnSlot.removeAllViews()
        gcBtnSlot.addView(
            MehoUiHelpers.iconButton(
                ctx, theme, MehoIcon.SPARKLES, 11.5f,
                tint = if (controller.isConnected) theme.secondary else theme.secondaryDim,
                boxWdp = 22f, boxHdp = 14f,
                contentDesc = "Run Go GC",
                enabled = controller.isConnected
            ) { controller.triggerGC() }
        )
    }

    private fun metaLabel(text: String, startDp: Float, mono: Boolean = false): TextView = TextView(ctx).apply {
        this.text = text
        MehoTheme.sp(this, 11f)
        if (mono) typeface = Typeface.MONOSPACE
        setTextColor(theme.secondary)
        maxLines = 1
        layoutParams = LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            marginStart = theme.dp(startDp)
        }
    }
}
