package com.keithxc.meho.ui

import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView
import com.keithxc.meho.core.MehoController

/**
 * Renders top inline error, notice, and Tailscale authorization banners for MehoWorkspaceView.
 */
class MehoBannersSection(
    private val ctx: Context,
    private val theme: MehoTheme,
    private val controller: MehoController,
    private val onOpenVpnSettings: () -> Unit,
    private val onDismissRender: () -> Unit
) {
    val container = LinearLayout(ctx).apply { orientation = LinearLayout.VERTICAL }

    fun render() {
        container.removeAllViews()
        val priv = controller.privacy

        controller.errorBanner?.let { err ->
            val actionLabel = if (err.contains("VPN", ignoreCase = true)) "Settings" else null
            container.addView(
                buildBannerRow(
                    MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.ALERT_TRIANGLE, 14f, theme.crimson),
                    priv.text(err),
                    theme.crimson,
                    actionText = actionLabel,
                    onAction = if (actionLabel != null) onOpenVpnSettings else null
                ) {
                    controller.errorBanner = null
                    onDismissRender()
                }
            )
            container.addView(theme.makeHairline(ctx))
        }

        controller.noticeBanner?.let { notice ->
            val dot = MehoDotView(ctx, theme, 5.5f).apply { setDotColor(theme.accent) }
            container.addView(
                buildBannerRow(dot, priv.text(notice), theme.secondary) {
                    controller.noticeBanner = null
                    onDismissRender()
                }
            )
            container.addView(theme.makeHairline(ctx))
        }

        controller.tailscaleAuthURL?.let { authUrl ->
            val row = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0, theme.dp(6f), 0, theme.dp(6f))
            }
            row.addView(MehoUiHelpers.smallIcon(ctx, theme, MehoIcon.LOCK, 14f, theme.accent))
            row.addView(LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginStart = theme.dp(8f)
                }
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
            row.addView(
                MehoUiHelpers.iconButton(ctx, theme, MehoIcon.EXTERNAL_LINK, 14f, theme.accent, 28f, 28f, contentDesc = "Open Auth URL") {
                    runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(authUrl))) }
                }
            )
            container.addView(row)
            container.addView(theme.makeHairline(ctx))
        }
    }

    private fun buildBannerRow(
        leading: View,
        text: String,
        textColor: Int,
        actionText: String? = null,
        onAction: (() -> Unit)? = null,
        onDismiss: () -> Unit
    ): LinearLayout = LinearLayout(ctx).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        setPadding(0, theme.dp(6f), 0, theme.dp(6f))
        addView(leading)
        addView(TextView(ctx).apply {
            this.text = text
            MehoTheme.sp(this, 12f)
            setTextColor(textColor)
            layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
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
}
