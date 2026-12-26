package com.keithxc.meho.ui

import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import android.util.TypedValue
import android.view.View
import kotlin.math.roundToInt

/**
 * Nib-inspired quiet editorial design tokens matching iOS MehoTheme.swift:
 * Continuous Warm Paper / Obsidian Dark canvas, crisp 0.5dp hairlines, zero card boxes,
 * monospaced light telemetry numerals, and one restrained emerald live accent.
 */
class MehoTheme(context: Context) {
    val isDark: Boolean =
        (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

    val density: Float = context.resources.displayMetrics.density

    val background: Int = if (isDark) Color.parseColor("#111114") else Color.parseColor("#FAF8F3")
    val ink: Int = if (isDark) Color.WHITE else Color.parseColor("#17171A")
    val secondary: Int = if (isDark) Color.parseColor("#9A9AA3") else Color.parseColor("#66666D")
    val secondaryMuted: Int = withAlpha(secondary, 0.75f)
    val secondaryDim: Int = withAlpha(secondary, 0.45f)
    val separator: Int = withAlpha(ink, 0.12f)
    val subtleFill: Int = withAlpha(ink, 0.045f)

    val accent: Int = if (isDark) Color.parseColor("#1ED088") else Color.parseColor("#16B374")
    val emerald: Int = accent
    val amber: Int = Color.rgb(224, 148, 26)
    val crimson: Int = Color.rgb(217, 64, 61)

    val popoverSurface: Int = if (isDark) Color.rgb(37, 38, 43) else Color.rgb(254, 252, 248)
    val popoverRim: Int = if (isDark) Color.argb(38, 255, 255, 255) else Color.argb(33, 38, 36, 31)
    val popoverDivider: Int = if (isDark) Color.argb(26, 255, 255, 255) else Color.argb(23, 38, 36, 31)

    val dotInactive: Int = withAlpha(ink, 0.22f)

    fun dp(value: Float): Int = (value * density).roundToInt()
    fun dpF(value: Float): Float = value * density
    fun hairlinePx(): Int = maxOf(1, (0.5f * density).roundToInt())

    fun delayColor(ms: Int): Int = when {
        ms <= 0 -> secondary
        ms < 180 -> emerald
        ms < 400 -> amber
        else -> crimson
    }

    fun makeHairline(context: Context): View = View(context).apply {
        setBackgroundColor(separator)
        layoutParams = android.widget.LinearLayout.LayoutParams(
            android.widget.LinearLayout.LayoutParams.MATCH_PARENT,
            hairlinePx()
        )
    }

    companion object {
        fun withAlpha(color: Int, alphaFraction: Float): Int {
            val a = (alphaFraction.coerceIn(0f, 1f) * 255f).roundToInt()
            return Color.argb(a, Color.red(color), Color.green(color), Color.blue(color))
        }

        fun sp(view: android.widget.TextView, sizeSp: Float) {
            view.setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp)
            view.includeFontPadding = false
        }
    }
}
