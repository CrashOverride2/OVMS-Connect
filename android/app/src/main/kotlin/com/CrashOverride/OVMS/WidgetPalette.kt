package com.CrashOverride.OVMS

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/** The colour roles a widget draws with: built-in (colors.xml) or exported by the app (`app`). */
data class WidgetPalette(
    val background: Int,
    val text: Int,
    val textSecondary: Int,
    val textTertiary: Int,
    val textQuaternary: Int,
    val accent: Int,
    val success: Int,
    val warning: Int,
    val danger: Int
) {
    companion object {
        fun dark(context: Context) = WidgetPalette(
            background = context.getColor(R.color.widget_background_dark),
            text = context.getColor(R.color.widget_text_primary),
            textSecondary = context.getColor(R.color.widget_text_secondary),
            textTertiary = context.getColor(R.color.widget_text_tertiary),
            textQuaternary = context.getColor(R.color.widget_text_quaternary),
            accent = context.getColor(R.color.widget_accent_info),
            success = context.getColor(R.color.widget_gauge_ok),
            warning = context.getColor(R.color.widget_gauge_warn),
            danger = context.getColor(R.color.widget_gauge_low)
        )

        fun light(context: Context) = WidgetPalette(
            background = context.getColor(R.color.widget_background_light),
            text = context.getColor(R.color.widget_light_text_primary),
            textSecondary = context.getColor(R.color.widget_light_text_secondary),
            textTertiary = context.getColor(R.color.widget_light_text_tertiary),
            textQuaternary = context.getColor(R.color.widget_light_text_quaternary),
            accent = context.getColor(R.color.widget_light_accent_info),
            success = context.getColor(R.color.widget_light_gauge_ok),
            warning = context.getColor(R.color.widget_light_gauge_warn),
            danger = context.getColor(R.color.widget_light_gauge_low)
        )

        /**
         * Parses `widget_app_palette_dark/_light`, an object of `RRGGBB` strings. Null if anything is
         * missing or malformed; the caller then uses the built-in palette. The export has no fourth
         * text tier, so the tertiary one stands in.
         */
        fun fromJson(json: String?): WidgetPalette? {
            if (json.isNullOrEmpty()) return null
            return try {
                val obj = JSONObject(json)
                fun color(name: String): Int {
                    val value = obj.getString(name).removePrefix("#")
                    require(value.length == 6) { "not RRGGBB" }
                    return (0xFF000000 or value.toLong(16)).toInt()
                }
                val tertiary = color("textTertiary")
                WidgetPalette(
                    background = color("background"),
                    text = color("text"),
                    textSecondary = color("textSecondary"),
                    textTertiary = tertiary,
                    textQuaternary = tertiary,
                    accent = color("accent"),
                    success = color("success"),
                    warning = color("warning"),
                    danger = color("danger")
                )
            } catch (e: Exception) {
                null
            }
        }
    }
}

/**
 * A colour that may differ between the system's light and dark mode. On API 31+ the launcher gets
 * both (`RemoteViews.setColorInt`) and switches without an update; below, the renderer picks one.
 */
data class DayNight(val day: Int, val night: Int) {
    fun resolve(isNight: Boolean): Int = if (isNight) night else day

    companion object {
        fun fixed(color: Int) = DayNight(color, color)
    }
}

/** The palette a widget uses in the system's light and in its dark mode. */
class WidgetScheme(val day: WidgetPalette, val night: WidgetPalette) {
    fun pair(role: (WidgetPalette) -> Int): DayNight = DayNight(role(day), role(night))

    companion object {
        /**
         * Resolves the `theme` option. `system` follows the OS; `app` uses the app's exported palettes
         * by the app's own mode, which may be `system` too (the default).
         */
        fun forTheme(context: Context, prefs: SharedPreferences, theme: String): WidgetScheme {
            val dark = WidgetPalette.dark(context)
            val light = WidgetPalette.light(context)
            return when (theme) {
                "light" -> WidgetScheme(light, light)
                "system" -> WidgetScheme(light, dark)
                "app" -> {
                    val app = AppTheme.read(prefs)
                    val appDark = app.dark ?: dark
                    val appLight = app.light ?: light
                    when (app.mode) {
                        "light" -> WidgetScheme(appLight, appLight)
                        "dark" -> WidgetScheme(appDark, appDark)
                        else -> WidgetScheme(appLight, appDark)
                    }
                }
                else -> WidgetScheme(dark, dark)
            }
        }
    }
}

/** What the app exported about its own theme (`widget_app_theme_mode`, palettes). */
class AppTheme(val mode: String, val dark: WidgetPalette?, val light: WidgetPalette?) {
    companion object {
        fun read(prefs: SharedPreferences) = AppTheme(
            mode = prefs.getString("flutter.widget_app_theme_mode", null) ?: "system",
            dark = WidgetPalette.fromJson(prefs.getString("flutter.widget_app_palette_dark", null)),
            light = WidgetPalette.fromJson(prefs.getString("flutter.widget_app_palette_light", null))
        )
    }
}

object WidgetAccent {
    /**
     * Resolves the `accent` option; null means the SOC colours (`soc`, or `vehicle` for a car without
     * a colour). `app` is the accent for the app's mode, not for this widget's theme.
     */
    fun resolve(
        context: Context,
        prefs: SharedPreferences,
        accent: String,
        vehicleColor: Int?
    ): DayNight? = when (accent) {
        "soc" -> null
        "vehicle" -> vehicleColor?.let { DayNight.fixed(it) }
        "app" -> {
            val app = AppTheme.read(prefs)
            val fallback = context.getColor(R.color.widget_accent_app_fallback)
            val dayAccent = app.light?.accent ?: fallback
            val nightAccent = app.dark?.accent ?: fallback
            when (app.mode) {
                "light" -> DayNight.fixed(dayAccent)
                "dark" -> DayNight.fixed(nightAccent)
                else -> DayNight(dayAccent, nightAccent)
            }
        }
        else -> PRESETS[accent]?.let { DayNight.fixed(context.getColor(it)) }
    }

    private val PRESETS = mapOf(
        "blue" to R.color.widget_accent_blue,
        "cyan" to R.color.widget_accent_cyan,
        "green" to R.color.widget_accent_green,
        "orange" to R.color.widget_accent_orange,
        "red" to R.color.widget_accent_red,
        "purple" to R.color.widget_accent_purple,
        "pink" to R.color.widget_accent_pink
    )
}
