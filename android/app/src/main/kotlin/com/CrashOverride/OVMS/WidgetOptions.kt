package com.CrashOverride.OVMS

import android.content.Context
import android.content.SharedPreferences

/**
 * One per-widget setting: persisted name, resource arrays of its option ids and labels, default.
 * The ids are a contract with the iOS widget and the app: arrays.xml holds them untranslated, and
 * stored values are checked against it on read.
 */
enum class WidgetOption(
    val key: String,
    val idsRes: Int,
    val labelsRes: Int,
    val default: String
) {
    FIELD1("field1", R.array.widget_field_ids, R.array.widget_field_labels, "range_auto"),
    FIELD2("field2", R.array.widget_field_ids, R.array.widget_field_labels, "battery_temp"),
    FIELD3("field3", R.array.widget_field_ids, R.array.widget_field_labels, "charge_power"),
    THEME("theme", R.array.widget_theme_ids, R.array.widget_theme_labels, "dark"),
    OPACITY("opacity", R.array.widget_opacity_ids, R.array.widget_opacity_labels, "100"),
    ACCENT("accent", R.array.widget_accent_ids, R.array.widget_accent_labels, "soc"),
    SOC_STYLE("soc_style", R.array.widget_soc_style_ids, R.array.widget_soc_style_labels, "auto"),
    RANGE_VARIANT(
        "range_variant",
        R.array.widget_range_variant_ids,
        R.array.widget_range_variant_labels,
        "estimated"
    ),
    TAP("tap", R.array.widget_tap_ids, R.array.widget_tap_labels, "overview");

    /** `widget_<option>_<appWidgetId>`, beside `widget_vehicle_id_<appWidgetId>`. */
    fun prefsKey(appWidgetId: Int): String = "widget_${key}_$appWidgetId"
}

/**
 * The settings of one placed widget, stored in [OVMSWidgetConfigActivity.WIDGET_PREFS_NAME] under
 * [WidgetOption.prefsKey]. A missing or unknown stored value reads as the option's default.
 */
class WidgetOptions(private val values: Map<WidgetOption, String>) {

    operator fun get(option: WidgetOption): String = values[option] ?: option.default

    val fields: List<String> get() = listOf(get(WidgetOption.FIELD1), get(WidgetOption.FIELD2), get(WidgetOption.FIELD3))
    val theme: String get() = get(WidgetOption.THEME)
    val accent: String get() = get(WidgetOption.ACCENT)
    val socStyle: String get() = get(WidgetOption.SOC_STYLE)
    val rangeVariant: String get() = get(WidgetOption.RANGE_VARIANT)
    val tap: String get() = get(WidgetOption.TAP)

    /** Background opacity in percent, 0..100. */
    val opacityPercent: Int get() = get(WidgetOption.OPACITY).toIntOrNull()?.coerceIn(0, 100) ?: 100

    companion object {
        /** Prefix of entries [moveWidgets] keeps for another provider's call. */
        private const val ASIDE = "restoring_"

        private fun prefs(context: Context): SharedPreferences =
            context.getSharedPreferences(OVMSWidgetConfigActivity.WIDGET_PREFS_NAME, Context.MODE_PRIVATE)

        fun read(context: Context, appWidgetId: Int): WidgetOptions {
            val prefs = prefs(context)
            val values = WidgetOption.entries.associateWith { option ->
                val stored = prefs.getString(option.prefsKey(appWidgetId), null)
                val known = context.resources.getStringArray(option.idsRes)
                if (stored != null && stored in known) stored else option.default
            }
            return WidgetOptions(values)
        }

        fun write(context: Context, appWidgetId: Int, options: WidgetOptions) {
            val editor = prefs(context).edit()
            for (option in WidgetOption.entries) {
                editor.putString(option.prefsKey(appWidgetId), options[option])
            }
            editor.apply()
        }

        /**
         * Moves everything stored per widget from [oldIds] to [newIds], the vehicle included. All is read
         * before anything is written, as a new id can be another widget's old one, even one of another
         * provider, whose own call may come before or after. What a move would overwrite for such a
         * widget is kept under [ASIDE] until that call.
         */
        fun moveWidgets(context: Context, oldIds: IntArray, newIds: IntArray) {
            val prefs = prefs(context)
            val keys: List<(Int) -> String> =
                WidgetOption.entries.map { option -> option::prefsKey } +
                    OVMSWidgetConfigActivity::getWidgetVehicleIdKey
            val pairs = oldIds.zip(newIds)
            val aside = pairs.map { (old, _) -> old }
                .filter { old -> keys.any { key -> prefs.contains(ASIDE + key(old)) } }
                .toSet()
            val moved = pairs.flatMap { (old, new) ->
                val from = if (old in aside) ASIDE else ""
                keys.map { key -> key(new) to prefs.getString(from + key(old), null) }
            }
            val editor = prefs.edit()
            for ((_, new) in pairs) {
                if (new in oldIds) continue
                for (key in keys) {
                    prefs.getString(key(new), null)?.let { editor.putString(ASIDE + key(new), it) }
                    editor.remove(key(new))
                }
            }
            for ((old, _) in pairs) {
                // If its entries were put aside, the plain ones belong to the widget that has the id now.
                val from = if (old in aside) ASIDE else ""
                for (key in keys) editor.remove(from + key(old))
            }
            // After the removals: of two calls for one key the later one wins.
            for ((key, value) in moved) if (value != null) editor.putString(key, value)
            editor.apply()
        }

        fun delete(context: Context, appWidgetId: Int) {
            val editor = prefs(context).edit()
            for (option in WidgetOption.entries) {
                editor.remove(option.prefsKey(appWidgetId))
            }
            editor.apply()
        }
    }
}
