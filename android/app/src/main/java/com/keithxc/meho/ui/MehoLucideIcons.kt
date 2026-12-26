package com.keithxc.meho.ui

import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.drawable.Drawable

enum class MehoIcon {
    POWER,
    SLIDERS_HORIZONTAL,
    CHECK,
    CHEVRON_DOWN,
    CHEVRON_UP,
    REFRESH_CW,
    DOWNLOAD,
    CLIPBOARD,
    TRASH_2,
    EXTERNAL_LINK,
    PLUS,
    ZAP,
    GLOBE,
    CPU,
    ALERT_TRIANGLE,
    COPY,
    SPARKLES,
    FOLDER_OPEN,
    X,
    ARROW_UP,
    ARROW_DOWN,
    LOCK,
    EYE,
    EYE_OFF,
    GAUGE,
    INFINITY,
    CLOCK,
    ARROW_UP_DOWN,
    LIST_FILTER,
    ARROW_UP_RIGHT,
    NETWORK,
    SAVE
}

/**
 * Pure Canvas Lucide Icons (24x24 viewBox, 1.75px round cap/join stroke)
 * matching iOS MehoLucideIcons.swift pixel-for-pixel.
 */
class LucideDrawable(
    private val icon: MehoIcon,
    private val sizePx: Int,
    private var color: Int,
    private val strokeWidth24: Float = 1.75f
) : Drawable() {

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        color = this@LucideDrawable.color
    }

    fun setTintColor(newColor: Int) {
        if (color != newColor) {
            color = newColor
            paint.color = newColor
            invalidateSelf()
        }
    }

    override fun getIntrinsicWidth(): Int = sizePx
    override fun getIntrinsicHeight(): Int = sizePx

    override fun draw(canvas: Canvas) {
        val b = bounds
        val w = if (b.width() > 0) b.width().toFloat() else sizePx.toFloat()
        val h = if (b.height() > 0) b.height().toFloat() else sizePx.toFloat()
        val s = minOf(w, h)
        val ox = b.left + (w - s) / 2f
        val oy = b.top + (h - s) / 2f
        val scale = s / 24f

        paint.color = color
        paint.strokeWidth = strokeWidth24 * scale

        val path = Path()
        fun px(x: Float) = ox + x * scale
        fun py(y: Float) = oy + y * scale
        fun line(x1: Float, y1: Float, x2: Float, y2: Float) {
            path.moveTo(px(x1), py(y1))
            path.lineTo(px(x2), py(y2))
        }
        fun circle(cx: Float, cy: Float, r: Float) {
            path.addOval(RectF(px(cx - r), py(cy - r), px(cx + r), py(cy + r)), Path.Direction.CW)
        }
        fun roundRect(x: Float, y: Float, rw: Float, rh: Float, r: Float) {
            path.addRoundRect(RectF(px(x), py(y), px(x + rw), py(y + rh)), r * scale, r * scale, Path.Direction.CW)
        }
        fun arc(cx: Float, cy: Float, r: Float, startDeg: Float, sweepDeg: Float) {
            path.addArc(RectF(px(cx - r), py(cy - r), px(cx + r), py(cy + r)), startDeg, sweepDeg)
        }

        when (icon) {
            MehoIcon.POWER -> {
                line(12f, 2f, 12f, 12f)
                arc(12f, 13f, 8f, -42f, 264f)
            }

            MehoIcon.SLIDERS_HORIZONTAL -> {
                line(21f, 4f, 14f, 4f); line(10f, 4f, 3f, 4f); line(14f, 2f, 14f, 6f)
                line(21f, 12f, 12f, 12f); line(8f, 12f, 3f, 12f); line(8f, 10f, 8f, 14f)
                line(21f, 20f, 16f, 20f); line(12f, 20f, 3f, 20f); line(16f, 18f, 16f, 22f)
            }

            MehoIcon.CHECK -> {
                path.moveTo(px(20f), py(6f))
                path.lineTo(px(9f), py(17f))
                path.lineTo(px(4f), py(12f))
            }

            MehoIcon.CHEVRON_DOWN -> {
                path.moveTo(px(6f), py(9f))
                path.lineTo(px(12f), py(15f))
                path.lineTo(px(18f), py(9f))
            }

            MehoIcon.CHEVRON_UP -> {
                path.moveTo(px(18f), py(15f))
                path.lineTo(px(12f), py(9f))
                path.lineTo(px(6f), py(15f))
            }

            MehoIcon.REFRESH_CW -> {
                arc(12f, 12f, 8f, -150f, 130f)
                path.moveTo(px(20f), py(4f)); path.lineTo(px(20f), py(9f)); path.lineTo(px(15f), py(9f))
                arc(12f, 12f, 8f, 30f, 130f)
                path.moveTo(px(4f), py(20f)); path.lineTo(px(4f), py(15f)); path.lineTo(px(9f), py(15f))
            }

            MehoIcon.DOWNLOAD -> {
                line(12f, 3f, 12f, 15f)
                path.moveTo(px(7f), py(10f)); path.lineTo(px(12f), py(15f)); path.lineTo(px(17f), py(10f))
                path.moveTo(px(21f), py(15f)); path.lineTo(px(21f), py(19f))
                path.quadTo(px(21f), py(21f), px(19f), py(21f))
                path.lineTo(px(5f), py(21f))
                path.quadTo(px(3f), py(21f), px(3f), py(19f))
                path.lineTo(px(3f), py(15f))
            }

            MehoIcon.CLIPBOARD -> {
                roundRect(8f, 2f, 8f, 4f, 1f)
                path.moveTo(px(16f), py(4f)); path.lineTo(px(18f), py(4f))
                path.quadTo(px(20f), py(4f), px(20f), py(6f))
                path.lineTo(px(20f), py(20f))
                path.quadTo(px(20f), py(22f), px(18f), py(22f))
                path.lineTo(px(6f), py(22f))
                path.quadTo(px(4f), py(22f), px(4f), py(20f))
                path.lineTo(px(4f), py(6f))
                path.quadTo(px(4f), py(4f), px(6f), py(4f))
                path.lineTo(px(8f), py(4f))
            }

            MehoIcon.TRASH_2 -> {
                line(3f, 6f, 21f, 6f)
                path.moveTo(px(8f), py(6f)); path.lineTo(px(8f), py(4f)); path.lineTo(px(16f), py(4f)); path.lineTo(px(16f), py(6f))
                path.moveTo(px(19f), py(6f)); path.lineTo(px(18f), py(20f)); path.lineTo(px(6f), py(20f)); path.lineTo(px(5f), py(6f))
                line(10f, 11f, 10f, 17f); line(14f, 11f, 14f, 17f)
            }

            MehoIcon.EXTERNAL_LINK -> {
                path.moveTo(px(15f), py(3f)); path.lineTo(px(21f), py(3f)); path.lineTo(px(21f), py(9f))
                line(10f, 14f, 21f, 3f)
                path.moveTo(px(18f), py(13f)); path.lineTo(px(18f), py(19f))
                path.quadTo(px(18f), py(21f), px(16f), py(21f))
                path.lineTo(px(5f), py(21f))
                path.quadTo(px(3f), py(21f), px(3f), py(19f))
                path.lineTo(px(3f), py(8f))
                path.quadTo(px(3f), py(6f), px(5f), py(6f))
                path.lineTo(px(11f), py(6f))
            }

            MehoIcon.PLUS -> {
                line(12f, 5f, 12f, 19f); line(5f, 12f, 19f, 12f)
            }

            MehoIcon.ZAP -> {
                path.moveTo(px(13f), py(2f))
                path.lineTo(px(3f), py(14f))
                path.lineTo(px(12f), py(14f))
                path.lineTo(px(11f), py(22f))
                path.lineTo(px(21f), py(10f))
                path.lineTo(px(12f), py(10f))
                path.close()
            }

            MehoIcon.GLOBE -> {
                circle(12f, 12f, 10f)
                line(2f, 12f, 22f, 12f)
                path.addOval(RectF(px(8f), py(2f), px(16f), py(22f)), Path.Direction.CW)
            }

            MehoIcon.CPU -> {
                roundRect(5f, 5f, 14f, 14f, 2f)
                roundRect(9f, 9f, 6f, 6f, 1f)
                line(9f, 2f, 9f, 5f); line(15f, 2f, 15f, 5f)
                line(9f, 19f, 9f, 22f); line(15f, 19f, 15f, 22f)
                line(2f, 9f, 5f, 9f); line(2f, 15f, 5f, 15f)
                line(19f, 9f, 22f, 9f); line(19f, 15f, 22f, 15f)
            }

            MehoIcon.ALERT_TRIANGLE -> {
                path.moveTo(px(12f), py(3f))
                path.lineTo(px(21f), py(19f))
                path.lineTo(px(3f), py(19f))
                path.close()
                line(12f, 9f, 12f, 13f)
                line(12f, 16.5f, 12.01f, 16.5f)
            }

            MehoIcon.COPY -> {
                roundRect(9f, 9f, 12f, 12f, 2f)
                path.moveTo(px(5f), py(15f)); path.lineTo(px(4f), py(15f))
                path.quadTo(px(3f), py(15f), px(3f), py(13f))
                path.lineTo(px(3f), py(5f))
                path.quadTo(px(3f), py(3f), px(5f), py(3f))
                path.lineTo(px(13f), py(3f))
                path.quadTo(px(15f), py(3f), px(15f), py(5f))
                path.lineTo(px(15f), py(6f))
            }

            MehoIcon.SPARKLES -> {
                path.moveTo(px(12f), py(3f)); path.lineTo(px(14f), py(9f)); path.lineTo(px(20f), py(11f))
                path.lineTo(px(14f), py(13f)); path.lineTo(px(12f), py(19f)); path.lineTo(px(10f), py(13f))
                path.lineTo(px(4f), py(11f)); path.lineTo(px(10f), py(9f)); path.close()
                line(19f, 3f, 19f, 6f); line(17.5f, 4.5f, 20.5f, 4.5f)
            }

            MehoIcon.FOLDER_OPEN -> {
                path.moveTo(px(3f), py(19f)); path.lineTo(px(5f), py(11f)); path.lineTo(px(21f), py(11f))
                path.lineTo(px(19f), py(19f)); path.close()
                path.moveTo(px(3f), py(19f)); path.lineTo(px(3f), py(6f))
                path.quadTo(px(3f), py(4f), px(5f), py(4f))
                path.lineTo(px(9f), py(4f)); path.lineTo(px(11f), py(7f)); path.lineTo(px(18f), py(7f))
                path.quadTo(px(20f), py(7f), px(20f), py(9f))
                path.lineTo(px(20f), py(11f))
            }

            MehoIcon.X -> {
                line(18f, 6f, 6f, 18f); line(6f, 6f, 18f, 18f)
            }

            MehoIcon.ARROW_UP -> {
                line(12f, 19f, 12f, 5f)
                path.moveTo(px(6f), py(11f)); path.lineTo(px(12f), py(5f)); path.lineTo(px(18f), py(11f))
            }

            MehoIcon.ARROW_DOWN -> {
                line(12f, 5f, 12f, 19f)
                path.moveTo(px(6f), py(13f)); path.lineTo(px(12f), py(19f)); path.lineTo(px(18f), py(13f))
            }

            MehoIcon.LOCK -> {
                roundRect(4f, 11f, 16f, 10f, 2f)
                path.moveTo(px(8f), py(11f)); path.lineTo(px(8f), py(7f))
                arc(12f, 7f, 4f, 180f, 180f)
                path.lineTo(px(16f), py(11f))
            }

            MehoIcon.EYE -> {
                path.moveTo(px(2f), py(12f))
                path.cubicTo(px(4.6f), py(7.2f), px(8f), py(5f), px(12f), py(5f))
                path.cubicTo(px(16f), py(5f), px(19.4f), py(7.2f), px(22f), py(12f))
                path.cubicTo(px(19.4f), py(16.8f), px(16f), py(19f), px(12f), py(19f))
                path.cubicTo(px(8f), py(19f), px(4.6f), py(16.8f), px(2f), py(12f))
                path.close()
                circle(12f, 12f, 3f)
            }

            MehoIcon.EYE_OFF -> {
                path.moveTo(px(9.88f), py(5.24f))
                path.cubicTo(px(10.56f), py(5.08f), px(11.27f), py(5f), px(12f), py(5f))
                path.cubicTo(px(16f), py(5f), px(19.4f), py(7.2f), px(22f), py(12f))
                path.cubicTo(px(21.4f), py(13.3f), px(20.6f), py(14.5f), px(19.6f), py(15.6f))
                path.moveTo(px(14.12f), py(18.76f))
                path.cubicTo(px(13.44f), py(18.92f), px(12.73f), py(19f), px(12f), py(19f))
                path.cubicTo(px(8f), py(19f), px(4.6f), py(16.8f), px(2f), py(12f))
                path.cubicTo(px(3.2f), py(9.8f), px(4.8f), py(7.9f), px(6.6f), py(6.7f))
                arc(12f, 12f, 3f, 45f, 180f)
                line(2f, 2f, 22f, 22f)
            }

            MehoIcon.GAUGE -> {
                line(12f, 14f, 16f, 10f)
                arc(12f, 14f, 9f, 150f, 240f)
            }

            MehoIcon.INFINITY -> {
                path.moveTo(px(6f), py(16f))
                path.cubicTo(px(11f), py(16f), px(13f), py(8f), px(18f), py(8f))
                arc(18f, 12f, 4f, -90f, 180f)
                path.cubicTo(px(13f), py(16f), px(11f), py(8f), px(6f), py(8f))
                arc(6f, 12f, 4f, -90f, -180f)
            }

            MehoIcon.CLOCK -> {
                circle(12f, 12f, 10f)
                path.moveTo(px(12f), py(6f)); path.lineTo(px(12f), py(12f)); path.lineTo(px(16f), py(14f))
            }

            MehoIcon.ARROW_UP_DOWN -> {
                path.moveTo(px(21f), py(16f)); path.lineTo(px(17f), py(20f)); path.lineTo(px(13f), py(16f))
                line(17f, 20f, 17f, 4f)
                path.moveTo(px(3f), py(8f)); path.lineTo(px(7f), py(4f)); path.lineTo(px(11f), py(8f))
                line(7f, 4f, 7f, 20f)
            }

            MehoIcon.LIST_FILTER -> {
                line(3f, 6f, 21f, 6f)
                line(7f, 12f, 17f, 12f)
                line(10f, 18f, 14f, 18f)
            }

            MehoIcon.ARROW_UP_RIGHT -> {
                line(7f, 17f, 17f, 7f)
                path.moveTo(px(7f), py(7f)); path.lineTo(px(17f), py(7f)); path.lineTo(px(17f), py(17f))
            }

            MehoIcon.NETWORK -> {
                roundRect(9f, 2f, 6f, 6f, 1f)
                roundRect(16f, 16f, 6f, 6f, 1f)
                roundRect(2f, 16f, 6f, 6f, 1f)
                line(12f, 8f, 12f, 12f)
                line(5f, 16f, 5f, 12f)
                line(19f, 16f, 19f, 12f)
                line(5f, 12f, 19f, 12f)
            }

            MehoIcon.SAVE -> {
                path.moveTo(px(15.2f), py(3f)); path.lineTo(px(5f), py(3f))
                path.quadTo(px(3f), py(3f), px(3f), py(5f))
                path.lineTo(px(3f), py(19f))
                path.quadTo(px(3f), py(21f), px(5f), py(21f))
                path.lineTo(px(19f), py(21f))
                path.quadTo(px(21f), py(21f), px(21f), py(19f))
                path.lineTo(px(21f), py(8.8f)); path.lineTo(px(15.2f), py(3f)); path.close()
                roundRect(7f, 13f, 10f, 8f, 1f)
                roundRect(7f, 3f, 8f, 5f, 1f)
            }
        }
        canvas.drawPath(path, paint)
    }

    override fun setAlpha(alpha: Int) {
        paint.alpha = alpha
        invalidateSelf()
    }

    override fun setColorFilter(colorFilter: ColorFilter?) {
        paint.colorFilter = colorFilter
        invalidateSelf()
    }

    @Deprecated("Deprecated in Java")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
}
