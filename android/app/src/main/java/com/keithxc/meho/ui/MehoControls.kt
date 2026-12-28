package com.keithxc.meho.ui

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupWindow
import android.widget.ScrollView
import android.widget.TextView

/**
 * Circular translucent glass power button matching iOS Liquid Glass power button:
 * - OFF: colorless frosted clear glass circle + crisp specular rim + ink power glyph.
 * - ON: glowing translucent emerald glass circle + emerald rim + emerald power glyph.
 * - Transitioning: crisp animated spinner arc.
 */
class MehoGlassPowerButton(
    context: Context,
    private val theme: MehoTheme,
    private val icon: MehoIcon = MehoIcon.POWER,
    private val label: String = "VPN"
) : View(context) {
    private var connected = false
    private var transitioning = false
    private var spinAngle = 0f

    private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val highlightPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val rimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
    private val spinPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val iconDrawable = LucideDrawable(
        icon = icon,
        sizePx = theme.dp(15.5f),
        color = theme.ink,
        strokeWidth24 = 1.95f
    )

    private val spinTicker = object : Runnable {
        override fun run() {
            if (!transitioning) return
            spinAngle = (spinAngle + 14f) % 360f
            invalidate()
            postDelayed(this, 16L)
        }
    }

    init {
        isClickable = true
        isFocusable = true
        contentDescription = "$label: Off"
    }

    fun setPowerState(isConnected: Boolean, isTransitioning: Boolean) {
        val changed = connected != isConnected || transitioning != isTransitioning
        connected = isConnected
        transitioning = isTransitioning
        contentDescription = "$label: ${if (isConnected) "On" else "Off"}"
        removeCallbacks(spinTicker)
        if (transitioning) post(spinTicker)
        if (changed) invalidate()
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(spinTicker)
        super.onDetachedFromWindow()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val size = theme.dp(38f)
        setMeasuredDimension(size, size)
    }

    override fun onDraw(canvas: Canvas) {
        val cx = width / 2f
        val cy = height / 2f
        val r = minOf(width, height) / 2f - theme.dpF(1f)

        // Base glass fill
        if (connected) {
            fillPaint.shader = LinearGradient(
                0f, cy - r, 0f, cy + r,
                MehoTheme.withAlpha(theme.accent, if (theme.isDark) 0.34f else 0.24f),
                MehoTheme.withAlpha(theme.accent, if (theme.isDark) 0.16f else 0.12f),
                Shader.TileMode.CLAMP
            )
        } else {
            fillPaint.shader = LinearGradient(
                0f, cy - r, 0f, cy + r,
                if (theme.isDark) Color.argb(42, 255, 255, 255) else Color.argb(225, 255, 255, 255),
                if (theme.isDark) Color.argb(18, 255, 255, 255) else Color.argb(150, 240, 237, 230),
                Shader.TileMode.CLAMP
            )
        }
        canvas.drawCircle(cx, cy, r, fillPaint)

        // Top specular glass sheen
        highlightPaint.shader = LinearGradient(
            0f, cy - r, 0f, cy,
            if (theme.isDark) Color.argb(38, 255, 255, 255) else Color.argb(120, 255, 255, 255),
            Color.TRANSPARENT,
            Shader.TileMode.CLAMP
        )
        canvas.drawCircle(cx, cy, r - theme.dpF(0.75f), highlightPaint)

        // Hairline glass rim
        rimPaint.strokeWidth = theme.dpF(0.9f)
        rimPaint.color = when {
            connected -> MehoTheme.withAlpha(theme.accent, if (theme.isDark) 0.62f else 0.50f)
            theme.isDark -> Color.argb(66, 255, 255, 255)
            else -> Color.argb(38, 23, 23, 26)
        }
        canvas.drawCircle(cx, cy, r, rimPaint)

        val glyphColor = if (connected) theme.accent else theme.ink
        if (transitioning) {
            spinPaint.color = glyphColor
            spinPaint.strokeWidth = theme.dpF(1.8f)
            val sr = theme.dpF(7.5f)
            canvas.drawArc(RectF(cx - sr, cy - sr, cx + sr, cy + sr), spinAngle, 250f, false, spinPaint)
        } else {
            val half = theme.dp(8f)
            iconDrawable.setTintColor(glyphColor)
            iconDrawable.setBounds((cx - half).toInt(), (cy - half).toInt(), (cx + half).toInt(), (cy + half).toInt())
            iconDrawable.draw(canvas)
        }
    }
}

/**
 * Compact iOS-aligned emerald toggle switch matching the tight Japanese row height.
 */
class MehoSwitch(context: Context, private val theme: MehoTheme) : View(context) {
    private var checked = false
    private var onCheckedChange: ((Boolean) -> Unit)? = null

    private val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val thumbPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }
    private val indicatorPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }

    init {
        isClickable = true
        isFocusable = true
        setOnClickListener {
            checked = !checked
            invalidate()
            onCheckedChange?.invoke(checked)
        }
    }

    fun bind(isChecked: Boolean, listener: (Boolean) -> Unit) {
        if (checked != isChecked) {
            checked = isChecked
            invalidate()
        }
        onCheckedChange = listener
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(theme.dp(39f), theme.dp(22f))
    }

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val radius = h / 2f

        trackPaint.color = if (checked) {
            theme.accent
        } else if (theme.isDark) {
            Color.argb(46, 255, 255, 255)
        } else {
            Color.argb(38, 23, 23, 26)
        }
        canvas.drawRoundRect(RectF(0f, 0f, w, h), radius, radius, trackPaint)

        // Subtle iOS-style on-state "|" indicator inside emerald track
        if (checked) {
            indicatorPaint.color = Color.argb(190, 255, 255, 255)
            indicatorPaint.strokeWidth = theme.dpF(1.3f)
            val ix = w * 0.27f
            canvas.drawLine(ix, h * 0.31f, ix, h * 0.69f, indicatorPaint)
        }

        val pad = theme.dpF(2.2f)
        val thumbR = radius - pad
        val cx = if (checked) w - pad - thumbR else pad + thumbR
        canvas.drawCircle(cx, radius, thumbR, thumbPaint)
    }
}

/**
 * Silex-style concentric opaque 18dp anchored popover matching iOS MehoAnchoredPopover.swift.
 */
data class MehoPopoverOption<T>(
    val value: T,
    val title: String,
    val subtitle: String? = null,
    val icon: MehoIcon? = null
)

object MehoAnchoredPopover {
    fun <T> show(
        anchor: View,
        theme: MehoTheme,
        title: String,
        note: String? = null,
        options: List<MehoPopoverOption<T>>,
        selection: T,
        onSelect: (T) -> Unit
    ) {
        val ctx = anchor.context
        val hasSubtitles = options.any { !it.subtitle.isNullOrEmpty() }
        val screenW = ctx.resources.displayMetrics.widthPixels
        val cardWidthPx = minOf(
            theme.dp(if (hasSubtitles) 304f else 236f),
            maxOf(theme.dp(210f), screenW - theme.dp(28f))
        )

        val card = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(theme.popoverSurface)
                cornerRadius = theme.dpF(18f)
                setStroke(theme.dp(1f), theme.popoverRim)
            }
            elevation = theme.dpF(14f)
            clipToOutline = true
        }

        val header = TextView(ctx).apply {
            text = title
            MehoTheme.sp(this, 13f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            setTextColor(theme.secondary)
            gravity = Gravity.CENTER_VERTICAL
            setPadding(theme.dp(14f), 0, theme.dp(14f), 0)
            layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(36f))
        }
        card.addView(header)
        card.addView(divider(ctx, theme))

        if (!note.isNullOrEmpty()) {
            val noteTv = TextView(ctx).apply {
                text = note
                MehoTheme.sp(this, 11.5f)
                setTextColor(theme.secondary)
                setPadding(theme.dp(14f), theme.dp(8f), theme.dp(14f), theme.dp(8f))
            }
            card.addView(noteTv)
            card.addView(divider(ctx, theme))
        }

        val listContainer = LinearLayout(ctx).apply {
            orientation = LinearLayout.VERTICAL
            val pad = theme.dp(8f)
            setPadding(pad, pad, pad, pad)
        }

        val popup = PopupWindow(card, cardWidthPx, ViewGroup.LayoutParams.WRAP_CONTENT, true).apply {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            isOutsideTouchable = true
            elevation = theme.dpF(14f)
        }

        options.forEachIndexed { idx, opt ->
            val selected = opt.value == selection
            val row = LinearLayout(ctx).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(theme.dp(10f), theme.dp(8.5f), theme.dp(10f), theme.dp(8.5f))
                if (selected) {
                    val fillAlpha = if (theme.isDark) 0.20f else 0.13f
                    background = GradientDrawable().apply {
                        setColor(MehoTheme.withAlpha(theme.accent, fillAlpha))
                        cornerRadius = theme.dpF(10f)
                        setStroke(theme.dp(1.25f), MehoTheme.withAlpha(theme.accent, 0.82f))
                    }
                }
                layoutParams = LinearLayout.LayoutParams(
                    ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply {
                    if (idx > 0) topMargin = theme.dp(4f)
                }
                setOnClickListener {
                    popup.dismiss()
                    onSelect(opt.value)
                }
            }

            if (opt.icon != null) {
                val iv = ImageView(ctx).apply {
                    setImageDrawable(
                        LucideDrawable(
                            icon = opt.icon,
                            sizePx = theme.dp(15f),
                            color = if (selected) theme.accent else theme.secondary,
                            strokeWidth24 = 1.8f
                        )
                    )
                    layoutParams = LinearLayout.LayoutParams(theme.dp(15f), theme.dp(15f)).apply {
                        marginEnd = theme.dp(10f)
                    }
                }
                row.addView(iv)
            }

            val textCol = LinearLayout(ctx).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f)
            }
            textCol.addView(TextView(ctx).apply {
                text = opt.title
                MehoTheme.sp(this, 13.5f)
                typeface = if (selected) Typeface.create("sans-serif-medium", Typeface.NORMAL) else Typeface.DEFAULT
                setTextColor(theme.ink)
            })
            if (!opt.subtitle.isNullOrEmpty()) {
                textCol.addView(TextView(ctx).apply {
                    text = opt.subtitle
                    MehoTheme.sp(this, 11f)
                    setTextColor(theme.secondary)
                })
            }
            row.addView(textCol)

            if (selected) {
                row.addView(ImageView(ctx).apply {
                    setImageDrawable(LucideDrawable(MehoIcon.CHECK, theme.dp(14f), theme.accent, 2.0f))
                    layoutParams = LinearLayout.LayoutParams(theme.dp(14f), theme.dp(14f)).apply {
                        marginStart = theme.dp(8f)
                    }
                })
            }
            listContainer.addView(row)
        }

        if (options.size > 6) {
            val scroll = ScrollView(ctx).apply {
                layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(340f))
                addView(listContainer)
            }
            card.addView(scroll)
        } else {
            card.addView(listContainer)
        }

        val loc = IntArray(2)
        anchor.getLocationOnScreen(loc)
        val xOff = (loc[0] + anchor.width - cardWidthPx).coerceIn(theme.dp(12f), screenW - cardWidthPx - theme.dp(12f)) - loc[0]
        popup.showAsDropDown(anchor, xOff, theme.dp(4f))
    }

    private fun divider(ctx: Context, theme: MehoTheme): View = View(ctx).apply {
        setBackgroundColor(theme.popoverDivider)
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, theme.dp(1f))
    }
}
