package com.CrashOverride.OVMS

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import kotlin.math.max
import kotlin.math.roundToInt

enum class GaugeShape { ARC, RING }

/**
 * Draws the filled part of the SOC gauge as a white bitmap, tinted through its ImageView
 * (`setColorFilter`, `setColorInt` for a day/night pair): RemoteViews cannot retint a ProgressBar
 * below API 31, and the colour is a per-widget option. The track is a static drawable
 * (`widget_track_*`).
 *
 * Bitmaps travel in a binder transaction of about 1 MB shared by every widget update, so the
 * scale is capped: a 96 dp gauge is at most 192 px square.
 */
object WidgetGauge {
    /** Stroke width as a share of the box; must match the track drawables. */
    const val STROKE_RATIO = 0.1f

    private const val MAX_SCALE = 2f
    private const val ARC_START = 150f
    private const val ARC_SWEEP = 240f

    private fun px(context: Context, dp: Int): Int {
        val scale = context.resources.displayMetrics.density.coerceAtMost(MAX_SCALE)
        return max(1, (dp * scale).roundToInt())
    }

    private fun whitePaint() = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE }

    /** The 240° arc (8 to 4 o'clock over the top) or the ring (from 12 o'clock), filled to [fraction]. */
    fun dial(context: Context, shape: GaugeShape, sizeDp: Int, fraction: Float): Bitmap {
        val size = px(context, sizeDp)
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val stroke = size * STROKE_RATIO
        val inset = stroke / 2
        val paint = whitePaint().apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
        }
        val (start, sweep) = when (shape) {
            GaugeShape.ARC -> ARC_START to ARC_SWEEP
            GaugeShape.RING -> -90f to 360f
        }
        val clamped = fraction.coerceIn(0f, 1f)
        if (clamped > 0f) {
            Canvas(bitmap).drawArc(
                RectF(inset, inset, size - inset, size - inset),
                start,
                sweep * clamped,
                false,
                paint
            )
        }
        return bitmap
    }

    /** A horizontal pill filled from the left to [fraction] of its width. */
    fun bar(context: Context, widthDp: Int, heightDp: Int, fraction: Float): Bitmap {
        val width = px(context, widthDp)
        val height = px(context, heightDp)
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        val clamped = fraction.coerceIn(0f, 1f)
        if (clamped > 0f) {
            // Never narrower than it is tall, or the pill is not round.
            val filled = max(height.toFloat(), width * clamped)
            val radius = height / 2f
            Canvas(bitmap).drawRoundRect(RectF(0f, 0f, filled, height.toFloat()), radius, radius, whitePaint())
        }
        return bitmap
    }
}
