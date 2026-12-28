package com.CrashOverride.OVMS

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** One saved vehicle as the widgets see it. */
data class WidgetVehicle(
    val id: String,
    val displayName: String,
    /** The vehicle's own map colour (opaque ARGB), or null when it has none. */
    val mapIconColor: Int?
)

/**
 * Reads the app's saved vehicle list (`flutter.saved_vehicles_data`) for the configuration
 * activity and for the renderer's `vehicle` accent.
 */
object WidgetVehicles {
    private val HEX_COLOR = Regex("^[0-9a-fA-F]{6}$")

    /**
     * The saved vehicles in stored order; null when the app has never written the list. Throws on an
     * unparseable list, so the activity can tell "no vehicles" from "unreadable".
     */
    fun load(context: Context): List<WidgetVehicle>? {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val raw = prefs.getString("flutter.saved_vehicles_data", null) ?: return null

        // Flutter stores a string list as a Base64 marker, '!' and the JSON array:
        // "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu![\"json1\",\"json2\"]".
        // Older versions stored the bare array.
        val separatorIndex = raw.indexOf('!')
        val json = if (separatorIndex != -1) raw.substring(separatorIndex + 1) else raw

        val array = JSONArray(json)
        val vehicles = mutableListOf<WidgetVehicle>()
        for (i in 0 until array.length()) {
            // Each element is either a JSON string (setStringList) or an object.
            val vehicle = when (val element = array.get(i)) {
                is String -> JSONObject(element)
                is JSONObject -> element
                else -> continue
            }
            val id = vehicle.optString("id", "")
            if (id.isEmpty()) continue
            val friendlyName = if (vehicle.isNull("friendlyName")) null else vehicle.optString("friendlyName")
            val displayName = if (friendlyName.isNullOrEmpty() || friendlyName == "null") id else friendlyName
            vehicles.add(WidgetVehicle(id, displayName, parseColor(vehicle)))
        }
        return vehicles
    }

    /** The vehicle with [id], or null when it is not saved or the list is unreadable. */
    fun find(context: Context, id: String): WidgetVehicle? =
        try {
            load(context)?.firstOrNull { it.id == id }
        } catch (e: Exception) {
            null
        }

    /** `mapIconColor` is `rrggbb`; anything malformed means "no colour" (SOC colours). */
    private fun parseColor(vehicle: JSONObject): Int? {
        if (vehicle.isNull("mapIconColor")) return null
        val value = vehicle.optString("mapIconColor", "")
        if (!HEX_COLOR.matches(value)) return null
        return (0xFF000000 or value.toLong(16)).toInt()
    }
}
