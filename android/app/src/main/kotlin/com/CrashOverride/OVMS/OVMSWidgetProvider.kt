package com.CrashOverride.OVMS

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.math.roundToInt

/**
 * The small/medium home screen widget, and the renderer for every widget of the app:
 * [OVMSStripWidgetProvider] and [OVMSMiniWidgetProvider] only add picker entries, and
 * [updateAppWidget] recognises their widgets by provider.
 */
open class OVMSWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
        // On every update, not only onEnabled: the system sends one after boot and app updates, the
        // app with every write, so the periodic work follows the configuration.
        syncWidgetUpdates(context)
    }

    /**
     * Re-renders on resize: [updateAppWidget] picks the small or medium layout from the width, which
     * only changes here. Otherwise the old layout stays until the next periodic update.
     */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        for (appWidgetId in appWidgetIds) {
            OVMSWidgetConfigActivity.deleteWidgetVehicleId(context, appWidgetId)
            WidgetOptions.delete(context, appWidgetId)
        }
    }

    /**
     * A restored home screen gives every widget a new id, under which its vehicle and settings are
     * stored; without the move they would be lost.
     */
    override fun onRestored(context: Context, oldWidgetIds: IntArray, newWidgetIds: IntArray) {
        super.onRestored(context, oldWidgetIds, newWidgetIds)
        WidgetOptions.moveWidgets(context, oldWidgetIds, newWidgetIds)
    }

    override fun onEnabled(context: Context) {
        syncWidgetUpdates(context)
    }

    override fun onDisabled(context: Context) {
        // All providers share one periodic worker; it stops only when no widget of any is left.
        syncWidgetUpdates(context)
    }

    companion object {
        private const val TAG = "OVMSWidget"
        private const val WIDGET_UPDATE_WORK_NAME = "ovms_widget_update"

        /**
         * How old cached data may be before the widget shows "No Data". Keep in step with
         * `loadFromUserDefaults` in `ios/OVMSWidget/OVMSWidget.swift`.
         */
        private const val MAX_DATA_AGE_SECONDS = 24 * 60 * 60L

        /** Widget width, in dp, at which the medium layout takes over. */
        private const val MEDIUM_LAYOUT_MIN_WIDTH_DP = 250

        /** Every provider whose widgets [updateAppWidget] renders. */
        private val PROVIDERS = listOf(
            OVMSWidgetProvider::class.java,
            OVMSStripWidgetProvider::class.java,
            OVMSMiniWidgetProvider::class.java
        )

        private fun debug(message: String) {
            if (BuildConfig.DEBUG) android.util.Log.d(TAG, message)
        }

        /** The ids of every placed widget of the app, of all providers. */
        fun allWidgetIds(context: Context): IntArray {
            val appWidgetManager = AppWidgetManager.getInstance(context)
            return PROVIDERS.flatMap { provider ->
                appWidgetManager.getAppWidgetIds(ComponentName(context, provider)).asList()
            }.toIntArray()
        }

        private fun kmToMiles(km: Double): Double = km * 0.621371
        private fun celsiusToFahrenheit(celsius: Double): Double = (celsius * 9.0 / 5.0) + 32.0

        /** Grouped by the locale: an odometer reads "77.003 km", not "77003 km". */
        private fun formatDistance(km: Double, useImperial: Boolean): String {
            val (value, unit) = if (useImperial) kmToMiles(km) to "mi" else km to "km"
            return "${String.format(Locale.getDefault(), "%,d", value.roundToInt())} $unit"
        }

        private fun formatTemperature(celsius: Double, useFahrenheit: Boolean): String {
            return if (useFahrenheit) {
                String.format(Locale.getDefault(), "%.1f°F", celsiusToFahrenheit(celsius))
            } else {
                String.format(Locale.getDefault(), "%.1f°C", celsius)
            }
        }

        /**
         * Schedules the periodic refresh while a widget is placed *and* a PyOVMS API server and key are
         * stored ([WidgetUpdateWorker] can refresh nothing without them), and cancels it otherwise.
         * Cheap to repeat: WorkManager is only asked when the answer changes within this process.
         */
        fun syncWidgetUpdates(context: Context) {
            // Read, compare and act under one lock: a worker that read the configuration before
            // saveApiKey wrote it must not cancel the work saveApiKey has just scheduled.
            synchronized(this) {
                val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val configured = !prefs.getString("flutter.widget_api_server", null).isNullOrEmpty() &&
                    !WidgetCredentialStore.readApiKey(context).isNullOrEmpty()
                val wanted = configured && allWidgetIds(context).isNotEmpty()
                if (scheduled == wanted) return
                scheduled = wanted
                if (wanted) {
                    scheduleWidgetUpdates(context)
                    debug("Periodic widget refresh scheduled")
                } else {
                    cancelWidgetUpdates(context)
                    debug("Periodic widget refresh not needed, cancelled")
                }
            }
        }

        /** What [syncWidgetUpdates] last asked WorkManager for in this process. */
        private var scheduled: Boolean? = null

        /** Every 15 minutes, while a network is available. */
        private fun scheduleWidgetUpdates(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

            val workRequest = PeriodicWorkRequestBuilder<WidgetUpdateWorker>(
                15, TimeUnit.MINUTES
            )
                .setConstraints(constraints)
                .build()

            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                WIDGET_UPDATE_WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                workRequest
            )
        }

        private fun cancelWidgetUpdates(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(WIDGET_UPDATE_WORK_NAME)
        }

        /**
         * Reads the cached metrics for one widget. The app writes every metric as
         * `widget_<metric>_<vehicleId>` and as bare `widget_<metric>`; the bare keys describe the
         * vehicle active at that write. [allowGlobalFallback] is true only when this widget follows the
         * active vehicle, or it would show another car's numbers.
         */
        private class WidgetMetrics(
            private val prefs: SharedPreferences,
            private val vehicleId: String,
            private val allowGlobalFallback: Boolean
        ) {
            private fun raw(metric: String): String? {
                prefs.getString("flutter.widget_${metric}_$vehicleId", null)?.let { return it }
                return if (allowGlobalFallback) prefs.getString("flutter.widget_$metric", null) else null
            }

            /** Null when the module has never reported this metric. */
            fun double(metric: String): Double? = raw(metric)?.toDoubleOrNull()
            fun int(metric: String): Int? = raw(metric)?.toIntOrNull()
            fun long(metric: String): Long? = raw(metric)?.toLongOrNull()
            fun bool(metric: String): Boolean = raw(metric)?.toBoolean() ?: false

            /** Null when never reported, so "unlocked" is never a stand-in for "unknown". */
            fun boolOrNull(metric: String): Boolean? = when (raw(metric)?.lowercase()) {
                "true" -> true
                "false" -> false
                else -> null
            }
        }

        /**
         * What one widget draws. A reading the module never reported is null, not 0, and its field is
         * hidden; a battery at or below freezing is a valid value.
         */
        private class WidgetData(
            val soc: Double?,
            val isCharging: Boolean,
            val chargeDurationFull: Int,
            val rangeEst: Double?,
            val rangeIdeal: Double?,
            val batteryTemp: Double?,
            val chargePower: Double?,
            val odometer: Double?,
            val voltage12v: Double?,
            val cabinTemp: Double?,
            val ambientTemp: Double?,
            val locked: Boolean?,
            val chargeLimit: Double?,
            val timestamp: Long,
            /** When the module reported the data; never later than [timestamp]. */
            val dataTime: Long,
            val useImperial: Boolean,
            val useFahrenheit: Boolean
        )

        /**
         * The layouts and their fixed geometry. Gauge and bar sizes must match the ImageViews in the
         * layout files: the bitmaps are drawn for exactly that box.
         */
        private enum class WidgetLayout(
            val layoutRes: Int,
            val gaugeDp: Int,
            val barWidthDp: Int,
            val barHeightDp: Int,
            /** What the `auto` SOC style means here. */
            val autoStyle: String,
            /** How many of field1..field3 the layout has room for. */
            val fieldCount: Int = 3
        ) {
            SMALL(R.layout.widget_small, 96, 64, 6, "arc"),
            MEDIUM(R.layout.widget_medium, 88, 64, 6, "ring"),
            STRIP(R.layout.widget_strip, 32, 48, 4, "bar"),
            MINI(R.layout.widget_mini, 52, 40, 4, "ring", fieldCount = 1)
        }

        /**
         * Sets colours on a RemoteViews. On API 31+ a colour that differs between light and dark mode is
         * set as both (`setColorInt`), so the launcher follows a mode switch without an update;
         * otherwise the one for the mode at update time.
         */
        private class Painter(
            private val views: RemoteViews,
            val scheme: WidgetScheme,
            private val isNight: Boolean
        ) {
            fun color(viewId: Int, method: String, color: DayNight) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && color.day != color.night) {
                    views.setColorInt(viewId, method, color.day, color.night)
                } else {
                    views.setInt(viewId, method, color.resolve(isNight))
                }
            }

            fun text(viewId: Int, role: (WidgetPalette) -> Int) = color(viewId, "setTextColor", scheme.pair(role))

            fun tint(viewId: Int, color: DayNight) = color(viewId, "setColorFilter", color)
        }

        /**
         * Which palette colour a field's icon takes under the `soc` accent. Same per field as
         * `WidgetFieldValue.tone` in `ios/OVMSWidget/WidgetFields.swift`.
         */
        private enum class IconRole { INFO, SUCCESS, WARNING }

        private class FieldContent(
            val icon: Int,
            val role: IconRole,
            val value: String,
            val label: String
        )

        /** The views of one field slot; [label] exists in the medium layout only. */
        private class FieldSlot(
            val container: Int,
            val icon: Int,
            val value: Int,
            val label: Int?,
            val valueRole: (WidgetPalette) -> Int
        )

        private fun slotsFor(layout: WidgetLayout): List<FieldSlot> {
            val labels = layout == WidgetLayout.MEDIUM
            // Small: the value under the number in the secondary tone, the bottom row in the tertiary.
            // Mini: its one value like the small widget's first.
            val firstRole: (WidgetPalette) -> Int =
                if (layout == WidgetLayout.SMALL || layout == WidgetLayout.MINI) { p -> p.textSecondary } else { p -> p.text }
            val restRole: (WidgetPalette) -> Int =
                if (layout == WidgetLayout.SMALL) { p -> p.textTertiary } else { p -> p.text }
            return listOf(
                FieldSlot(
                    R.id.widget_field1, R.id.widget_field1_icon, R.id.widget_field1_value,
                    if (labels) R.id.widget_field1_label else null, firstRole
                ),
                FieldSlot(
                    R.id.widget_field2, R.id.widget_field2_icon, R.id.widget_field2_value,
                    if (labels) R.id.widget_field2_label else null, restRole
                ),
                FieldSlot(
                    R.id.widget_field3, R.id.widget_field3_icon, R.id.widget_field3_value,
                    if (labels) R.id.widget_field3_label else null, restRole
                )
            ).take(layout.fieldCount)
        }

        private fun layoutFor(appWidgetManager: AppWidgetManager, appWidgetId: Int): WidgetLayout {
            when (appWidgetManager.getAppWidgetInfo(appWidgetId)?.provider?.className) {
                OVMSStripWidgetProvider::class.java.name -> return WidgetLayout.STRIP
                OVMSMiniWidgetProvider::class.java.name -> return WidgetLayout.MINI
            }
            val minWidth = appWidgetManager.getAppWidgetOptions(appWidgetId)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            return if (minWidth >= MEDIUM_LAYOUT_MIN_WIDTH_DP) WidgetLayout.MEDIUM else WidgetLayout.SMALL
        }

        /** Whether [appWidgetId] is a mini widget, which shows field1 only. */
        internal fun isMiniWidget(context: Context, appWidgetId: Int): Boolean =
            AppWidgetManager.getInstance(context).getAppWidgetInfo(appWidgetId)?.provider?.className ==
                OVMSMiniWidgetProvider::class.java.name

        /** Renders one widget of any provider; the layout follows from its provider and size. */
        internal fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            val configuredVehicleId = OVMSWidgetConfigActivity.getWidgetVehicleId(context, appWidgetId)

            val vehicleId = configuredVehicleId
                ?: prefs.getString("flutter.active_vehicle_id", null)
                ?: "Vehicle"

            val metrics = WidgetMetrics(
                prefs = prefs,
                vehicleId = vehicleId,
                // The bare keys describe the vehicle `widget_vehicle_id` names (same write), so they
                // only serve a widget that follows the active vehicle, and only while that is still
                // the same car: `active_vehicle_id` moves at the switch, the bare keys with the new
                // car's first write, which never comes for a car that reports no SOC.
                allowGlobalFallback = configuredVehicleId == null &&
                    prefs.getString("flutter.widget_vehicle_id", null) == vehicleId
            )

            val timestamp = metrics.long("timestamp") ?: 0L
            val data = WidgetData(
                // Null, not 0.0: a vehicle that has not reported its SOC is not an empty battery.
                soc = metrics.double("soc"),
                isCharging = metrics.bool("is_charging"),
                chargeDurationFull = metrics.int("charge_duration_full") ?: 0,
                rangeEst = metrics.double("range_est"),
                rangeIdeal = metrics.double("range_ideal"),
                batteryTemp = metrics.double("battery_temp"),
                chargePower = metrics.double("charge_power"),
                odometer = metrics.double("odometer"),
                voltage12v = metrics.double("voltage_12v"),
                cabinTemp = metrics.double("cabin_temp"),
                ambientTemp = metrics.double("ambient_temp"),
                locked = metrics.boolOrNull("locked"),
                chargeLimit = metrics.double("charge_limit_soc"),
                timestamp = timestamp,
                // Absent on a transport without a module clock (V2) and in older stored data.
                dataTime = metrics.long("data_time")?.takeIf { it in 1..timestamp } ?: timestamp,
                useImperial = prefs.getBoolean("flutter.widget_use_imperial", false),
                useFahrenheit = prefs.getBoolean("flutter.widget_use_fahrenheit", false)
            )

            debug("Widget $appWidgetId - vehicle $vehicleId, SOC ${data.soc}, charging ${data.isCharging}, ts ${data.timestamp}")

            // The SOC must be there too: a vehicle selected before it ever reported has a timestamp
            // without a reading, and "0 %" would be wrong.
            val hasValidData = data.soc != null && data.timestamp > 0 &&
                (System.currentTimeMillis() / 1000 - data.timestamp) < MAX_DATA_AGE_SECONDS

            val options = WidgetOptions.read(context, appWidgetId)
            val isNight = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                Configuration.UI_MODE_NIGHT_YES
            val scheme = WidgetScheme.forTheme(context, prefs, options.theme)
            val vehicleColor = if (options.accent == "vehicle") {
                WidgetVehicles.find(context, vehicleId)?.mapIconColor
            } else {
                null
            }
            val accent = WidgetAccent.resolve(context, prefs, options.accent, vehicleColor)

            val layout = layoutFor(appWidgetManager, appWidgetId)
            val views = RemoteViews(context.packageName, layout.layoutRes)
            val geometry = applyGeometry(
                views, layout, gaugeShape(socStyle(layout, options)),
                appWidgetManager.getAppWidgetOptions(appWidgetId)
            )
            render(
                context, views, Painter(views, scheme, isNight), layout, geometry, appWidgetId,
                vehicleId, data, hasValidData, options, accent
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun socStyle(layout: WidgetLayout, options: WidgetOptions): String =
            if (options.socStyle == "auto") layout.autoStyle else options.socStyle

        /** Null for the styles without a dial (`bar`, `number`). */
        private fun gaugeShape(style: String): GaugeShape? = when (style) {
            "arc" -> GaugeShape.ARC
            "ring" -> GaugeShape.RING
            else -> null
        }

        /** The bitmap sizes of one widget instance, in dp. */
        private class GaugeGeometry(val gaugeDp: Int, val barWidthDp: Int, val barHeightDp: Int)

        /**
         * Fits the small, mini and strip widget to their cell, whose size varies by launcher and grid
         * (on a Pixel some 150 dp tall with five rows, 110 dp with six). Text sizes follow the size the launcher reports on
         * every API level; icons, the bar and the strip's gauge on API 31+; the mini gauge scales by its
         * layout. Text is in dp, not sp: it is derived from a dp box, and a large font setting would
         * push "100%" out of the ring.
         *
         * Medium keeps its fixed geometry, as do small below API 31 (its gauge box cannot be resized
         * there) and a launcher that reports no size.
         */
        private fun applyGeometry(
            views: RemoteViews,
            layout: WidgetLayout,
            shape: GaugeShape?,
            options: Bundle
        ): GaugeGeometry {
            val fixed = GaugeGeometry(layout.gaugeDp, layout.barWidthDp, layout.barHeightDp)
            // Portrait: the launcher reports the width as the minimum and the height as the maximum.
            val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            if (width <= 0 || height <= 0) return fixed
            val resizable = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
            fun textSize(id: Int, dp: Float) =
                views.setTextViewTextSize(id, android.util.TypedValue.COMPLEX_UNIT_DIP, dp)
            fun square(id: Int, dp: Float) {
                if (!resizable) return
                views.setViewLayoutWidth(id, dp, android.util.TypedValue.COMPLEX_UNIT_DIP)
                views.setViewLayoutHeight(id, dp, android.util.TypedValue.COMPLEX_UNIT_DIP)
            }
            fun box(id: Int, widthDp: Float, heightDp: Float) {
                if (!resizable) return
                views.setViewLayoutWidth(id, widthDp, android.util.TypedValue.COMPLEX_UNIT_DIP)
                views.setViewLayoutHeight(id, heightDp, android.util.TypedValue.COMPLEX_UNIT_DIP)
            }

            fun marginTop(id: Int, dp: Float) {
                if (!resizable) return
                views.setViewLayoutMargin(id, RemoteViews.MARGIN_TOP, dp, android.util.TypedValue.COMPLEX_UNIT_DIP)
            }

            return when (layout) {
                WidgetLayout.SMALL -> {
                    if (!resizable) return fixed
                    // widget_small.xml pads 8 dp all round; the bottom row holds two values side by side.
                    val lineText = minOf(height * 0.078f, (width - 16f) / 13f).coerceIn(11f, 14f)
                    val room = height - 16f - 2 * lineText * 1.35f
                    val isRing = shape == GaugeShape.RING
                    // The lowest fifth of the box is empty under the arc's open foot. A short cell
                    // moves the bottom row up into it rather than shrinking the gauge further.
                    val foot = if (isRing) 0f else 0.2f
                    val ringGap = if (isRing) 2f else 0f
                    val wanted = if (isRing) room - ringGap else maxOf(room, minOf(room / (1 - foot), 96f))
                    val gauge = wanted.coerceAtMost(minOf(width - 16f, 140f)).coerceAtLeast(40f)
                    val spare = room - gauge - ringGap
                    // Centred by what is drawn, so the empty foot counts as space below.
                    val above = (spare + gauge * foot) / 2
                    marginTop(R.id.widget_gauge_box, above)
                    // widget_ring_spacer takes 6 dp of its own.
                    marginTop(R.id.widget_bottom_row, spare - above + ringGap - if (isRing) 6f else 0f)
                    square(R.id.widget_gauge_box, gauge)
                    textSize(R.id.widget_soc_text, gauge * 0.25f)
                    val fieldText = (gauge * 0.125f).coerceIn(if (isRing) 9f else 10f, 16f)
                    textSize(R.id.widget_field1_value, fieldText)
                    square(R.id.widget_field1_icon, fieldText * 0.85f)
                    for (id in listOf(
                        R.id.widget_vehicle_id, R.id.widget_charging_status,
                        R.id.widget_field2_value, R.id.widget_field3_value
                    )) textSize(id, lineText)
                    for (id in listOf(
                        R.id.widget_charging_icon, R.id.widget_field2_icon, R.id.widget_field3_icon
                    )) square(id, lineText * 0.95f)
                    val barWidth = gauge * 0.67f
                    val barHeight = (gauge * 0.06f).coerceIn(4f, 8f)
                    box(R.id.widget_bar, barWidth, barHeight)
                    GaugeGeometry(gauge.roundToInt(), barWidth.roundToInt(), barHeight.roundToInt())
                }
                WidgetLayout.MINI -> {
                    // widget_mini.xml pads 8 dp all round.
                    val innerWidth = width - 16f
                    val innerHeight = height - 16f
                    val fieldText = (minOf(innerWidth, innerHeight) * 0.12f).coerceIn(10f, 15f)
                    val fieldLine = fieldText * 1.35f + 3f
                    val gauge = minOf(innerWidth, innerHeight - fieldLine).coerceIn(40f, 140f)
                    textSize(R.id.widget_soc_text, gauge * 0.24f)
                    textSize(R.id.widget_field1_value, fieldText)
                    square(R.id.widget_field1_icon, fieldText)
                    square(R.id.widget_charging_icon, gauge * 0.14f)
                    val barWidth = gauge * 0.7f
                    val barHeight = (gauge * 0.06f).coerceIn(4f, 8f)
                    box(R.id.widget_bar, barWidth, barHeight)
                    GaugeGeometry(
                        gauge.roundToInt(),
                        if (resizable) barWidth.roundToInt() else layout.barWidthDp,
                        if (resizable) barHeight.roundToInt() else layout.barHeightDp
                    )
                }
                WidgetLayout.STRIP -> {
                    val socText = (height * 0.2f).coerceIn(18f, 30f)
                    // Each of the three cells shares what the 10 dp side padding and the SOC column
                    // leave. "77.003 km" in bold needs about seven times its text size, or it is cut.
                    val socColumn = maxOf(52f, socText * 2.8f) + 8f
                    val cell = (width - 20f - socColumn) / 3f
                    val fieldText = minOf(height * 0.12f, cell / 7f).coerceIn(11f, 20f)
                    textSize(R.id.widget_soc_text, socText)
                    textSize(R.id.widget_vehicle_id, (height * 0.075f).coerceIn(10f, 13f))
                    for ((icon, value) in listOf(
                        R.id.widget_field1_icon to R.id.widget_field1_value,
                        R.id.widget_field2_icon to R.id.widget_field2_value,
                        R.id.widget_field3_icon to R.id.widget_field3_value
                    )) {
                        textSize(value, fieldText)
                        square(icon, fieldText)
                    }
                    square(R.id.widget_charging_icon_inline, fieldText)
                    val gauge = (height * 0.42f).coerceIn(32f, 64f)
                    square(R.id.widget_gauge, gauge)
                    square(R.id.widget_charging_icon, gauge * 0.38f)
                    val barWidth = (socText * 2.8f).coerceIn(48f, 84f)
                    val barHeight = (socText * 0.18f).coerceIn(4f, 7f)
                    box(R.id.widget_bar, barWidth, barHeight)
                    if (!resizable) return fixed
                    GaugeGeometry(gauge.roundToInt(), barWidth.roundToInt(), barHeight.roundToInt())
                }
                else -> fixed
            }
        }

        private fun render(
            context: Context,
            views: RemoteViews,
            painter: Painter,
            layout: WidgetLayout,
            geometry: GaugeGeometry,
            appWidgetId: Int,
            vehicleId: String,
            data: WidgetData,
            hasValidData: Boolean,
            options: WidgetOptions,
            accent: DayNight?
        ) {
            val scheme = painter.scheme
            applyClickHandler(context, views, appWidgetId, vehicleId, options.tap)

            painter.tint(R.id.widget_background, scheme.pair { it.background })
            views.setInt(R.id.widget_background, "setImageAlpha", options.opacityPercent * 255 / 100)

            // Named even without data, so the user sees which widget is stale. Medium names it only
            // in the no-data state, under the message; mini has no room.
            if (layout == WidgetLayout.SMALL || layout == WidgetLayout.STRIP) {
                views.setTextViewText(R.id.widget_vehicle_id, vehicleId)
                painter.text(R.id.widget_vehicle_id) { it.textTertiary }
            }

            val soc = if (hasValidData) (data.soc ?: 0.0).roundToInt().coerceIn(0, 100) else 0
            val isCharging = hasValidData && data.isCharging
            views.setTextViewText(R.id.widget_soc_text, if (hasValidData) "$soc%" else "—")
            painter.text(R.id.widget_soc_text) { it.text }

            val style = socStyle(layout, options)
            val shape = gaugeShape(style)
            bindGauge(context, views, painter, layout, geometry, style, shape, soc, hasValidData, gaugeColor(scheme, soc, isCharging, accent))
            if (layout == WidgetLayout.SMALL) {
                views.setViewVisibility(
                    R.id.widget_ring_spacer,
                    if (shape == GaugeShape.RING) View.VISIBLE else View.GONE
                )
            }
            bindChargingIndicator(views, painter, layout, shape, isCharging, accent ?: scheme.pair { it.success })

            val slots = slotsFor(layout)
            if (!hasValidData) {
                val first = slots[0]
                views.setViewVisibility(first.container, View.VISIBLE)
                views.setViewVisibility(first.icon, View.GONE)
                views.setTextViewText(first.value, context.getString(R.string.widget_no_data))
                painter.text(first.value, first.valueRole)
                first.label?.let {
                    views.setTextViewText(it, vehicleId)
                    painter.text(it) { p -> p.textTertiary }
                }
                for (slot in slots.drop(1)) views.setViewVisibility(slot.container, View.GONE)
                if (layout == WidgetLayout.MEDIUM) views.setTextViewText(R.id.widget_last_update, "")
                return
            }

            // A layout with fewer slots ignores the fields it has no room for.
            val fields = options.fields.take(slots.size)
            resolveSlots(context, fields, data, options.rangeVariant).forEachIndexed { index, content ->
                bindField(views, painter, slots[index], content, accent)
            }

            if (layout == WidgetLayout.MEDIUM) {
                views.setTextViewText(R.id.widget_last_update, formatLastUpdate(context, data.dataTime))
                painter.text(R.id.widget_last_update) { it.textQuaternary }
            }
        }

        /**
         * The gauge colour. Under the `soc` accent it is the SOC band, mirroring
         * `WidgetPalette.socColor` in `ios/OVMSWidget/WidgetPalette.swift`; otherwise the accent, but
         * always red below 20 %.
         */
        private fun gaugeColor(scheme: WidgetScheme, soc: Int, isCharging: Boolean, accent: DayNight?): DayNight =
            when {
                accent == null && isCharging -> scheme.pair { it.success }
                soc < 20 -> scheme.pair { it.danger }
                accent != null -> accent
                soc < 50 -> scheme.pair { it.warning }
                else -> scheme.pair { it.success }
            }

        private fun bindGauge(
            context: Context,
            views: RemoteViews,
            painter: Painter,
            layout: WidgetLayout,
            geometry: GaugeGeometry,
            style: String,
            shape: GaugeShape?,
            soc: Int,
            hasValidData: Boolean,
            fillColor: DayNight
        ) {
            val dialVisibility = if (shape != null) View.VISIBLE else View.GONE
            if (layout == WidgetLayout.STRIP) {
                views.setViewVisibility(R.id.widget_gauge, dialVisibility)
            } else {
                views.setViewVisibility(R.id.widget_gauge_track, dialVisibility)
            }
            if (shape != null) {
                views.setImageViewResource(
                    R.id.widget_gauge_track,
                    if (shape == GaugeShape.ARC) R.drawable.widget_track_arc else R.drawable.widget_track_ring
                )
            }
            // No fill without data: the bare track says "no reading".
            if (shape != null && hasValidData) {
                views.setImageViewBitmap(R.id.widget_gauge_fill, WidgetGauge.dial(context, shape, geometry.gaugeDp, soc / 100f))
                painter.tint(R.id.widget_gauge_fill, fillColor)
                views.setViewVisibility(R.id.widget_gauge_fill, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_gauge_fill, View.GONE)
            }

            val showBar = style == "bar"
            views.setViewVisibility(R.id.widget_bar, if (showBar) View.VISIBLE else View.GONE)
            if (showBar && hasValidData) {
                views.setImageViewBitmap(
                    R.id.widget_bar_fill,
                    WidgetGauge.bar(context, geometry.barWidthDp, geometry.barHeightDp, soc / 100f)
                )
                painter.tint(R.id.widget_bar_fill, fillColor)
                views.setViewVisibility(R.id.widget_bar_fill, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_bar_fill, View.GONE)
            }
        }

        private fun bindChargingIndicator(
            views: RemoteViews,
            painter: Painter,
            layout: WidgetLayout,
            shape: GaugeShape?,
            isCharging: Boolean,
            color: DayNight
        ) {
            val visibility = if (isCharging) View.VISIBLE else View.GONE
            when (layout) {
                WidgetLayout.SMALL -> {
                    views.setViewVisibility(R.id.widget_charging_icon, visibility)
                    views.setViewVisibility(R.id.widget_charging_status, visibility)
                    painter.tint(R.id.widget_charging_icon, color)
                    painter.color(R.id.widget_charging_status, "setTextColor", color)
                }
                WidgetLayout.MEDIUM, WidgetLayout.MINI -> {
                    views.setViewVisibility(R.id.widget_charging_icon, visibility)
                    painter.tint(R.id.widget_charging_icon, color)
                }
                WidgetLayout.STRIP -> {
                    // Inside the gauge when there is one, beside the number otherwise.
                    val inGauge = shape != null
                    views.setViewVisibility(R.id.widget_charging_icon, if (inGauge) visibility else View.GONE)
                    views.setViewVisibility(R.id.widget_charging_icon_inline, if (inGauge) View.GONE else visibility)
                    painter.tint(R.id.widget_charging_icon, color)
                    painter.tint(R.id.widget_charging_icon_inline, color)
                }
            }
        }

        /**
         * Renders a field in any layout: hides the slot when there is nothing to show, otherwise fills
         * icon, value and (medium only) label.
         */
        private fun bindField(
            views: RemoteViews,
            painter: Painter,
            slot: FieldSlot,
            content: FieldContent?,
            accent: DayNight?
        ) {
            if (content == null) {
                views.setViewVisibility(slot.container, View.GONE)
                return
            }
            views.setViewVisibility(slot.container, View.VISIBLE)
            views.setViewVisibility(slot.icon, View.VISIBLE)
            views.setImageViewResource(slot.icon, content.icon)
            val scheme = painter.scheme
            painter.tint(
                slot.icon,
                accent ?: when (content.role) {
                    IconRole.INFO -> scheme.pair { it.accent }
                    IconRole.SUCCESS -> scheme.pair { it.success }
                    IconRole.WARNING -> scheme.pair { it.warning }
                }
            )
            views.setTextViewText(slot.value, content.value)
            painter.text(slot.value, slot.valueRole)
            slot.label?.let {
                views.setTextViewText(it, content.label)
                painter.text(it) { p -> p.textTertiary }
            }
        }

        /** Fields that mean something only while the car charges. */
        private val CHARGING_ONLY_FIELDS = setOf("charge_power", "time_to_full")

        /**
         * Stand-ins for a charging-only field while the car is not charging: the first the car reports
         * that the widget does not show already. Same list and rule as `WidgetData.standIns` in
         * `ios/OVMSWidget/WidgetFields.swift`.
         */
        private val STAND_IN_FIELDS = listOf(
            "odometer", "battery_temp", "range", "voltage_12v",
            "ambient_temp", "cabin_temp", "lock_state", "charge_limit"
        )

        /** [resolveField] with the field it actually shows: `range_auto` is range or time to full. */
        private fun resolveShown(context: Context, field: String, data: WidgetData, rangeVariant: String): Pair<String, FieldContent>? {
            if (field == "range_auto") {
                resolveField(context, "time_to_full", data, rangeVariant)?.let { return "time_to_full" to it }
                return resolveField(context, "range", data, rangeVariant)?.let { "range" to it }
            }
            return resolveField(context, field, data, rangeVariant)?.let { field to it }
        }

        /** The content of each slot, with stand-ins for idle charging-only fields. */
        private fun resolveSlots(context: Context, fields: List<String>, data: WidgetData, rangeVariant: String): List<FieldContent?> {
            val resolved = fields.map { resolveShown(context, it, data, rangeVariant) }.toMutableList()
            val shown = resolved.mapNotNull { it?.first }.toMutableSet()
            fields.forEachIndexed { index, field ->
                if (resolved[index] != null || field !in CHARGING_ONLY_FIELDS) return@forEachIndexed
                val standIn = STAND_IN_FIELDS.asSequence()
                    .filter { it !in shown }
                    .mapNotNull { resolveShown(context, it, data, rangeVariant) }
                    .firstOrNull() ?: return@forEachIndexed
                resolved[index] = standIn
                shown += standIn.first
            }
            return resolved.map { it?.second }
        }

        /** A field's content; null when it has nothing to show (never reported, not charging, `none`). */
        private fun resolveField(context: Context, field: String, data: WidgetData, rangeVariant: String): FieldContent? {
            fun range(): FieldContent? {
                // `ideal` falls back to the estimate, as a module may report only one range.
                val km = (if (rangeVariant == "ideal") data.rangeIdeal else null) ?: data.rangeEst ?: return null
                return FieldContent(
                    R.drawable.ic_widget_range, IconRole.INFO,
                    formatDistance(km, data.useImperial), context.getString(R.string.widget_range)
                )
            }

            fun timeToFull(): FieldContent? {
                if (!data.isCharging || data.chargeDurationFull <= 0) return null
                return FieldContent(
                    R.drawable.ic_widget_time, IconRole.INFO,
                    formatDuration(data.chargeDurationFull), context.getString(R.string.widget_time_to_full)
                )
            }

            fun temperature(celsius: Double?, icon: Int, role: IconRole, label: Int): FieldContent? =
                celsius?.let {
                    FieldContent(icon, role, formatTemperature(it, data.useFahrenheit), context.getString(label))
                }

            return when (field) {
                "range_auto" -> timeToFull() ?: range()
                "range" -> range()
                "time_to_full" -> timeToFull()
                "battery_temp" -> temperature(data.batteryTemp, R.drawable.ic_widget_temperature, IconRole.WARNING, R.string.widget_battery)
                "cabin_temp" -> temperature(data.cabinTemp, R.drawable.ic_widget_car, IconRole.WARNING, R.string.widget_cabin)
                "ambient_temp" -> temperature(data.ambientTemp, R.drawable.ic_widget_sun, IconRole.WARNING, R.string.widget_outside)
                "charge_power" -> {
                    val power = data.chargePower
                    if (data.isCharging && power != null && power > 0) {
                        FieldContent(
                            R.drawable.ic_widget_power, IconRole.SUCCESS,
                            String.format(Locale.getDefault(), "%.1f kW", power),
                            context.getString(R.string.widget_power)
                        )
                    } else {
                        null
                    }
                }
                "odometer" -> data.odometer?.let {
                    FieldContent(
                        R.drawable.ic_widget_odometer, IconRole.INFO,
                        formatDistance(it, data.useImperial), context.getString(R.string.widget_odometer)
                    )
                }
                "voltage_12v" -> data.voltage12v?.let {
                    FieldContent(
                        R.drawable.ic_widget_battery_12v, IconRole.WARNING,
                        String.format(Locale.getDefault(), "%.1f V", it), context.getString(R.string.widget_12v)
                    )
                }
                "lock_state" -> data.locked?.let { locked ->
                    if (locked) {
                        FieldContent(
                            R.drawable.ic_widget_lock, IconRole.SUCCESS,
                            context.getString(R.string.widget_locked), context.getString(R.string.widget_doors)
                        )
                    } else {
                        FieldContent(
                            R.drawable.ic_widget_unlock, IconRole.WARNING,
                            context.getString(R.string.widget_unlocked), context.getString(R.string.widget_doors)
                        )
                    }
                }
                "charge_limit" -> data.chargeLimit?.roundToInt()?.takeIf { it > 0 }?.let {
                    FieldContent(
                        R.drawable.ic_widget_flag, IconRole.SUCCESS,
                        String.format(Locale.getDefault(), "%d %%", it), context.getString(R.string.widget_limit)
                    )
                }
                else -> null
            }
        }

        /**
         * Opens the app on this widget's vehicle at the view of its `tap` option
         * (`ovms://vehicle?id=<id>&open=<tap>`). The request code is the widget id, not the vehicle id's
         * hash: hashes collide, and two widgets need independent PendingIntents.
         */
        private fun applyClickHandler(
            context: Context,
            views: RemoteViews,
            appWidgetId: Int,
            vehicleId: String,
            tap: String
        ) {
            val uri = Uri.Builder()
                .scheme("ovms")
                .authority("vehicle")
                .appendQueryParameter("id", vehicleId)
                .appendQueryParameter("open", tap)
                .build()
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = uri
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_container, pendingIntent)
        }

        private fun formatDuration(minutes: Int): String {
            return if (minutes < 60) {
                "${minutes}m"
            } else {
                val hours = minutes / 60
                val mins = minutes % 60
                "${hours}h ${mins}m"
            }
        }

        private fun formatLastUpdate(context: Context, timestamp: Long): String {
            val now = System.currentTimeMillis() / 1000
            val diff = now - timestamp

            return when {
                diff < 60 -> context.getString(R.string.widget_last_update_now)
                diff < 3600 -> context.getString(R.string.widget_last_update_minutes, (diff / 60).toInt())
                diff < 2 * 86400 -> context.getString(R.string.widget_last_update_hours, (diff / 3600).toInt())
                else -> context.getString(R.string.widget_last_update_days, (diff / 86400).toInt())
            }
        }
    }
}
