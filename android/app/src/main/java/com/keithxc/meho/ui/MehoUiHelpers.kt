package com.keithxc.meho.ui

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

class MehoDotView(context: Context, private val theme: MehoTheme, private val sizeDp: Float) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var dotColor: Int = theme.dotInactive

    fun setDotColor(color: Int) {
        if (dotColor != color) {
            dotColor = color
            invalidate()
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val px = theme.dp(sizeDp)
        setMeasuredDimension(px, px)
    }

    override fun onDraw(canvas: Canvas) {
        paint.color = dotColor
        val r = minOf(width, height) / 2f
        canvas.drawCircle(width / 2f, height / 2f, r, paint)
    }
}

class MehoCapsuleBar(context: Context, private val theme: MehoTheme) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private var ratio = 0f
    private var fillColor = theme.accent
    private var active = false

    fun update(newRatio: Float, color: Int, isActive: Boolean) {
        val clamped = newRatio.coerceIn(0f, 1f)
        if (ratio != clamped || fillColor != color || active != isActive) {
            ratio = clamped
            fillColor = color
            active = isActive
            invalidate()
        }
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val w = MeasureSpec.getSize(widthMeasureSpec)
        setMeasuredDimension(w, theme.dp(2.5f).coerceAtLeast(3))
    }

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val r = h / 2f
        paint.color = theme.separator
        canvas.drawRoundRect(RectF(0f, 0f, w, h), r, r, paint)
        if (active) {
            val fillW = maxOf(w * ratio, theme.dpF(4f)).coerceAtMost(w)
            paint.color = fillColor
            canvas.drawRoundRect(RectF(0f, 0f, fillW, h), r, r, paint)
        }
    }
}

object MehoUiHelpers {
    fun iconButton(
        ctx: Context,
        theme: MehoTheme,
        icon: MehoIcon,
        iconDp: Float,
        tint: Int,
        boxWdp: Float = 26f,
        boxHdp: Float = 24f,
        strokeWidth: Float = 1.75f,
        contentDesc: String,
        enabled: Boolean = true,
        onClick: () -> Unit
    ): FrameLayout {
        val box = FrameLayout(ctx).apply {
            layoutParams = LinearLayout.LayoutParams(theme.dp(boxWdp), theme.dp(boxHdp))
            isClickable = enabled
            isFocusable = enabled
            contentDescription = contentDesc
            if (enabled) setOnClickListener { onClick() }
        }
        val iv = ImageView(ctx).apply {
            setImageDrawable(LucideDrawable(icon, theme.dp(iconDp), tint, strokeWidth))
            layoutParams = FrameLayout.LayoutParams(theme.dp(iconDp), theme.dp(iconDp), Gravity.CENTER)
        }
        box.addView(iv)
        return box
    }

    fun sectionHeader(
        ctx: Context,
        theme: MehoTheme,
        title: String,
        subtitle: String? = null,
        trailing: View? = null
    ): LinearLayout {
        return LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, theme.dp(7f), 0, theme.dp(2f))
            layoutParams = LinearLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            )

            addView(TextView(ctx).apply {
                text = title.uppercase()
                MehoTheme.sp(this, 10.5f)
                typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
                letterSpacing = 0.05f
                setTextColor(theme.secondary)
                maxLines = 1
            })

            if (!subtitle.isNullOrEmpty()) {
                addView(TextView(ctx).apply {
                    text = subtitle
                    MehoTheme.sp(this, 11f)
                    setTextColor(theme.secondaryMuted)
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.MIDDLE
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply {
                        marginStart = theme.dp(6f)
                        marginEnd = theme.dp(4f)
                    }
                })
            } else {
                addView(View(ctx).apply {
                    layoutParams = LinearLayout.LayoutParams(0, 1, 1f)
                })
            }

            if (trailing != null) addView(trailing)
        }
    }

    fun verticalRule(ctx: Context, theme: MehoTheme, heightDp: Float = 36f): View = View(ctx).apply {
        setBackgroundColor(theme.separator)
        layoutParams = LinearLayout.LayoutParams(theme.hairlinePx(), theme.dp(heightDp)).apply {
            gravity = Gravity.CENTER_VERTICAL
        }
    }

    fun smallIcon(ctx: Context, theme: MehoTheme, icon: MehoIcon, dp: Float, color: Int, stroke: Float = 1.8f): ImageView =
        ImageView(ctx).apply {
            setImageDrawable(LucideDrawable(icon, theme.dp(dp), color, stroke))
            layoutParams = LinearLayout.LayoutParams(theme.dp(dp), theme.dp(dp))
        }
}
