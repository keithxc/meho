package com.keithxc.meho.ui

import android.content.Context
import android.graphics.Typeface
import android.text.TextUtils
import android.view.Gravity
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView
import com.keithxc.meho.core.CountryDirectMode
import com.keithxc.meho.core.EditableVLESSNode
import com.keithxc.meho.core.MehoController
import com.keithxc.meho.core.MehoFormat

/**
 * Renders VLESS · PROXY, TAILSCALE · TAILNET, and ROUTING & GEOIP hairline sections
 * matching iOS NodesSectionView + RulesSectionView 1:1.
 */
class MehoNodesRulesSection(
    private val ctx: Context,
    private val theme: MehoTheme,
    private val controller: MehoController,
    private val onAddVless: () -> Unit,
    private val onEditVless: (EditableVLESSNode) -> Unit,
    private val onEditTailscale: () -> Unit
) {
    val nodesContainer = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }
    val rulesContainer = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }

    private var lastNodesKey = ""
    private var lastRulesKey = ""

    fun render(force: Boolean) {
        renderNodes(force)
        renderRules(force)
    }

    private fun renderNodes(force: Boolean) {
        val priv = controller.privacy
        val liveMap = (controller.proxyGroups + controller.standaloneNodes).associateBy { it.name }
        val proxyGroup = controller.proxyGroups.firstOrNull { it.name == "PROXY" }
        val tailnetGroup = controller.proxyGroups.firstOrNull { it.name == "TAILNET" }

        val key = buildString {
            append(controller.isConnected).append('|')
            append(controller.isProxyActive).append('|')
            append(controller.isTailnetActive).append('|')
            append(priv.isMasked).append('|')
            append(controller.editableVLESSNodes).append('|')
            append(controller.editableTailscaleNode).append('|')
            append(controller.testingProxies).append('|')
            append(proxyGroup).append('|')
            append(tailnetGroup).append('|')
            append(controller.tailscaleNote).append('|')
            controller.editableVLESSNodes.forEach { append(liveMap[it.name]?.delay ?: 0).append(',') }
            controller.editableTailscaleNode?.let { append(liveMap[it.name]?.delay ?: 0) }
        }
        if (!force && key == lastNodesKey) return
        lastNodesKey = key

        nodesContainer.removeAllViews()

        val vlessTrailing = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(
                MehoUiHelpers.iconButton(
                    ctx, theme, MehoIcon.GAUGE, 14f,
                    if (controller.isProxyActive) theme.secondary else theme.secondaryDim,
                    contentDesc = "Ping All VLESS Nodes",
                    enabled = controller.isProxyActive
                ) {
                    if (proxyGroup != null) controller.testGroupDelays(proxyGroup) else controller.testAllNodes()
                }
            )
            addView(
                MehoUiHelpers.iconButton(
                    ctx, theme, MehoIcon.PLUS, 14.5f, theme.accent,
                    strokeWidth = 1.9f, contentDesc = "Add VLESS Node",
                    onClick = onAddVless
                )
            )
        }
        val proxySubtitle = if (controller.isSplitTunnelActive) {
            "Bypassed (Split Tunnel)"
        } else {
            proxyGroup?.now?.let { priv.text(it) }
        }
        nodesContainer.addView(MehoUiHelpers.sectionHeader(ctx, theme, "VLESS · PROXY", proxySubtitle, vlessTrailing))
        nodesContainer.addView(theme.makeHairline(ctx))

        if (controller.editableVLESSNodes.isEmpty()) {
            val emptyRow = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(6f), 0, theme.dp(6f))
                setOnClickListener { onAddVless() }
                addView(TextView(ctx).apply {
                    text = "No VLESS nodes — tap + to paste vless://"
                    MehoTheme.sp(this, 13f)
                    setTextColor(theme.secondary)
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                })
                addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.PLUS, 14.5f, theme.accent))
            }
            nodesContainer.addView(emptyRow)
            nodesContainer.addView(theme.makeHairline(ctx))
        } else {
            for (node in controller.editableVLESSNodes) {
                val live = liveMap[node.name]
                val isSelected = controller.isProxyActive && proxyGroup?.now == node.name
                val testing = node.name in controller.testingProxies

                val row = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    setPadding(0, theme.dp(4f), 0, theme.dp(4f))
                }
                val tapArea = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                    setOnClickListener {
                        if (controller.isProxyActive && proxyGroup != null && proxyGroup.selectable) {
                            controller.selectProxy(proxyGroup.name, node.name)
                        } else if (controller.isProxyActive) {
                            controller.testDelay(node.name)
                        }
                    }
                }
                tapArea.addView(MehoDotView(ctx, theme, 6f).apply {
                    setDotColor(if (isSelected) theme.accent else theme.dotInactive)
                    layoutParams = LinearLayout.LayoutParams(theme.dp(6f), theme.dp(6f)).apply {
                        marginEnd = theme.dp(8f)
                    }
                })

                val textCol = LinearLayout(ctx).apply {
                    orientation = LinearLayout.VERTICAL
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                    addView(TextView(ctx).apply {
                        text = priv.text(node.name)
                        MehoTheme.sp(this, 13.5f)
                        typeface = if (isSelected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                        setTextColor(theme.ink)
                        maxLines = 1
                        ellipsize = TextUtils.TruncateAt.END
                    })
                    addView(TextView(ctx).apply {
                        text = "${priv.endpoint(node.server, node.port)} · ${node.security.uppercase()}"
                        MehoTheme.sp(this, 11f)
                        typeface = Typeface.MONOSPACE
                        setTextColor(theme.secondary)
                        maxLines = 1
                        ellipsize = TextUtils.TruncateAt.MIDDLE
                    })
                }
                tapArea.addView(textCol)
                tapArea.addView(delayTextView(live?.delay ?: 0, testing))
                row.addView(tapArea)

                row.addView(
                    MehoUiHelpers.iconButton(
                        ctx, theme, MehoIcon.SLIDERS_HORIZONTAL, 13.5f, theme.secondary,
                        boxWdp = 28f, boxHdp = 28f, contentDesc = "Edit ${node.name}"
                    ) { onEditVless(node) }
                )

                nodesContainer.addView(row)
                nodesContainer.addView(theme.makeHairline(ctx))
            }
        }

        // TAILSCALE · TAILNET section
        val ts = controller.editableTailscaleNode
        val tsTrailing = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            if (ts != null) {
                addView(
                    MehoUiHelpers.iconButton(
                        ctx, theme, MehoIcon.GAUGE, 14f,
                        if (controller.isTailnetActive) theme.secondary else theme.secondaryDim,
                        contentDesc = "Ping Tailscale",
                        enabled = controller.isTailnetActive
                    ) { controller.testDelay(ts.name) }
                )
            }
            addView(
                MehoUiHelpers.iconButton(
                    ctx, theme, MehoIcon.SLIDERS_HORIZONTAL, 13.5f, theme.accent,
                    contentDesc = "Edit Tailscale",
                    onClick = onEditTailscale
                )
            )
        }
        nodesContainer.addView(MehoUiHelpers.sectionHeader(ctx, theme, "TAILSCALE · TAILNET", ts?.hostname, tsTrailing))
        nodesContainer.addView(theme.makeHairline(ctx))

        if (ts != null) {
            val live = liveMap[ts.name]
            val testing = ts.name in controller.testingProxies
            val row = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(5f), 0, theme.dp(5f))
            }
            row.addView(MehoDotView(ctx, theme, 6f).apply {
                setDotColor(if (controller.isTailnetActive) theme.accent else theme.dotInactive)
                layoutParams = LinearLayout.LayoutParams(theme.dp(6f), theme.dp(6f)).apply {
                    marginEnd = theme.dp(8f)
                }
            })
            val col = LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                addView(TextView(ctx).apply {
                    text = if (ts.controlURL.isEmpty()) "Official Tailscale" else priv.url(ts.controlURL)
                    MehoTheme.sp(this, 12.5f)
                    typeface = Typeface.MONOSPACE
                    setTextColor(theme.ink)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.MIDDLE
                })
                addView(TextView(ctx).apply {
                    val note = when {
                        controller.isConnected && !controller.isTailnetActive -> "Paused (Proxy Only · tsnet off)"
                        controller.isTailnetActive && controller.tailscaleNote != null -> controller.tailscaleNote!!
                        controller.isSplitTunnelActive -> "Split Tunnel (public traffic direct)"
                        controller.isTailnetActive -> "Connected inside single tunnel"
                        else -> "Embedded tsnet ready"
                    }
                    text = priv.text(note)
                    MehoTheme.sp(this, 11f)
                    setTextColor(theme.secondary)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                })
            }
            row.addView(col)

            val members = tailnetGroup?.all.orEmpty()
            if (controller.isTailnetActive && members.size > 1) {
                val activeMember = tailnetGroup?.now ?: ts.name
                val routePicker = LinearLayout(ctx).apply {
                    orientation = LinearLayout.HORIZONTAL
                    gravity = Gravity.CENTER_VERTICAL
                    setPadding(theme.dp(4f), theme.dp(4f), theme.dp(4f), theme.dp(4f))
                    val activeIcon = if (activeMember.equals("DIRECT", true)) MehoIcon.ARROW_UP_RIGHT else MehoIcon.NETWORK
                    addView(MehoUiHelpers.smallIcon(ctx, theme, activeIcon, 14f, theme.accent, 1.85f))
                    addView(
                        MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.CHEVRON_DOWN, 11f, theme.secondary),
                        LinearLayout.LayoutParams(theme.dp(11f), theme.dp(11f)).apply { marginStart = theme.dp(2f) }
                    )
                    setOnClickListener {
                        if (!controller.isTailnetActive) return@setOnClickListener
                        val opts = members.map { m ->
                            MehoPopoverOption(
                                value = m,
                                title = m,
                                subtitle = if (m.equals("DIRECT", true)) "Bypass embedded tsnet" else "Route Tailnet via embedded tsnet",
                                icon = if (m.equals("DIRECT", true)) MehoIcon.ARROW_UP_RIGHT else MehoIcon.NETWORK
                            )
                        }
                        MehoAnchoredPopover.show(this, theme, "Tailnet Route", options = opts, selection = activeMember) { picked ->
                            controller.selectProxy("TAILNET", picked)
                        }
                    }
                }
                row.addView(routePicker)
            }

            row.addView(delayTextView(if (controller.isTailnetActive) (live?.delay ?: 0) else 0, testing))
            nodesContainer.addView(row)
        } else {
            val row = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(6f), 0, theme.dp(6f))
                setOnClickListener { onEditTailscale() }
                addView(TextView(ctx).apply {
                    text = "Configure Headscale / Tailscale"
                    MehoTheme.sp(this, 12.5f)
                    setTextColor(theme.secondary)
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
                })
                addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.PLUS, 14f, theme.accent))
            }
            nodesContainer.addView(row)
        }
        nodesContainer.addView(theme.makeHairline(ctx))
    }

    private fun renderRules(force: Boolean) {
        val sw = controller.ruleSwitches
        val key = "$sw|${controller.geoIPSize}|${controller.geoSiteSize}|${controller.isDownloadingGeo}"
        if (!force && key == lastRulesKey) return
        lastRulesKey = key

        rulesContainer.removeAllViews()
        val ipSz = controller.geoIPSize
        val siteSz = controller.geoSiteSize
        val geoSub = when {
            ipSz != null && siteSz != null -> MehoFormat.bytes(ipSz + siteSz)
            ipSz != null -> "${MehoFormat.bytes(ipSz)} (no geosite)"
            else -> "Missing"
        }
        val dlBtn = MehoUiHelpers.iconButton(
            ctx, theme, MehoIcon.DOWNLOAD, 14f,
            if (controller.isDownloadingGeo) theme.accent else theme.secondary,
            contentDesc = "Update Geo Databases",
            enabled = !controller.isDownloadingGeo
        ) { controller.downloadGeoDatabases() }

        rulesContainer.addView(MehoUiHelpers.sectionHeader(ctx, theme, "ROUTING & GEOIP", geoSub, dlBtn))
        rulesContainer.addView(theme.makeHairline(ctx))

        val countryRow = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(5f), 0, theme.dp(5f))
        }
        countryRow.addView(LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            addView(TextView(ctx).apply {
                text = "Country Direct"
                MehoTheme.sp(this, 13.5f)
                setTextColor(theme.ink)
                maxLines = 1
            })
            addView(TextView(ctx).apply {
                text = sw.countryMode.subtitle
                MehoTheme.sp(this, 10.5f)
                setTextColor(theme.secondary)
                maxLines = 1
                ellipsize = TextUtils.TruncateAt.END
            })
        })

        val countryTrigger = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(theme.dp(4f), theme.dp(4f), 0, theme.dp(4f))
            addView(TextView(ctx).apply {
                text = sw.countryMode.shortLabel
                MehoTheme.sp(this, 12.5f)
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                setTextColor(theme.accent)
            })
            addView(
                MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.CHEVRON_DOWN, 11.5f, theme.accent),
                LinearLayout.LayoutParams(theme.dp(11.5f), theme.dp(11.5f)).apply { marginStart = theme.dp(3f) }
            )
            setOnClickListener {
                val opts = CountryDirectMode.entries.map { mode ->
                    MehoPopoverOption(
                        value = mode,
                        title = mode.title,
                        subtitle = mode.subtitle,
                        icon = if (mode == CountryDirectMode.NONE) MehoIcon.ZAP else MehoIcon.GLOBE
                    )
                }
                MehoAnchoredPopover.show(
                    anchor = this,
                    theme = theme,
                    title = "Country Direct GeoIP",
                    note = "Uses offline geoip.metadb ISO country codes; hot-reloads immediately.",
                    options = opts,
                    selection = sw.countryMode
                ) { picked ->
                    val cnApps = picked == CountryDirectMode.CN
                    controller.applyRuleSwitches(sw.copy(countryMode = picked, cnAppsDirect = cnApps))
                }
            }
        }
        countryRow.addView(countryTrigger)
        rulesContainer.addView(countryRow)
        rulesContainer.addView(theme.makeHairline(ctx))

        addRuleRow("Tailscale Private Net", "100.64/10 + MagicDNS → TAILNET", sw.tailnetSplit) {
            controller.applyRuleSwitches(sw.copy(tailnetSplit = it))
        }
        addRuleRow("LAN Direct", "192.168 / 10 / 172.16 / local", sw.lanDirect) {
            controller.applyRuleSwitches(sw.copy(lanDirect = it))
        }
        addRuleRow("Apple & iCloud Direct", "GEOSITE apple/icloud + 17/8 (tv/news→PROXY)", sw.appleDirect) {
            controller.applyRuleSwitches(sw.copy(appleDirect = it))
        }
        addRuleRow("China Apps Direct", "WeChat, XHS, Steam, GEOSITE,cn", sw.cnAppsDirect) {
            controller.applyRuleSwitches(sw.copy(cnAppsDirect = it))
        }
        addRuleRow("Overseas Fast Proxy", "GitHub, Google, GFW, !cn → PROXY", sw.overseasFastProxy) {
            controller.applyRuleSwitches(sw.copy(overseasFastProxy = it))
        }
        addRuleRow("Block Invalid Domains", "Reject .invalid, .example, single-label", sw.blockInvalidDomains) {
            controller.applyRuleSwitches(sw.copy(blockInvalidDomains = it))
        }
        addRuleRow("Anti-DNS Leak", "Overseas DoH forced through #PROXY", sw.antiDNSLeak) {
            controller.applyRuleSwitches(sw.copy(antiDNSLeak = it))
        }
    }

    private fun addRuleRow(title: String, detail: String, isOn: Boolean, onChange: (Boolean) -> Unit) {
        val row = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(3.5f), 0, theme.dp(3.5f))
            addView(LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginEnd = theme.dp(8f)
                }
                addView(TextView(ctx).apply {
                    text = title
                    MehoTheme.sp(this, 13f)
                    setTextColor(theme.ink)
                    maxLines = 1
                })
                addView(TextView(ctx).apply {
                    text = detail
                    MehoTheme.sp(this, 10.5f)
                    setTextColor(theme.secondary)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                    layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                        topMargin = theme.dp(1.5f)
                    }
                })
            })
            addView(MehoSwitch(ctx, theme).apply { bind(isOn, onChange) })
        }
        rulesContainer.addView(row)
        rulesContainer.addView(theme.makeHairline(ctx))
    }

    private fun delayTextView(delay: Int, testing: Boolean): TextView = TextView(ctx).apply {
        text = when {
            testing -> "…"
            delay in 1..65534 -> "$delay ms"
            else -> "—"
        }
        MehoTheme.sp(this, 12.5f)
        typeface = Typeface.MONOSPACE
        gravity = Gravity.END
        setTextColor(if (testing) theme.secondary else if (delay in 1..65534) theme.delayColor(delay) else theme.secondaryDim)
        minWidth = theme.dp(46f)
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            marginStart = theme.dp(6f)
            marginEnd = theme.dp(4f)
        }
    }
}
