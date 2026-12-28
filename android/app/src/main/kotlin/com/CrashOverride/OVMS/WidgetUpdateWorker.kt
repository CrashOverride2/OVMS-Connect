package com.CrashOverride.OVMS

import android.appwidget.AppWidgetManager
import android.content.Context
import android.net.Uri
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.ParseException
import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

/** Fetches the widgets' data from the PyOVMS API every 15 minutes, without a Flutter engine. */
class WidgetUpdateWorker(
    context: Context,
    params: WorkerParameters
) : CoroutineWorker(context, params) {

    companion object {
        private const val TAG = "WidgetUpdateWorker"

        /** 2020-01-01: a module that says less has no clock yet. */
        private const val OLDEST_MODULE_TIME = 1577836800L

        private val METRIC_NAMES = arrayOf(
            "v.b.soc",
            "v.b.range.est",
            "v.c.charging",
            "v.c.duration.full",
            "v.b.temp",
            "v.b.power",
            "v.c.power",
            "v.e.on",
            "v.c.duration.soc",
            "v.c.limit.soc",
            "v.p.speed",
            "v.p.odometer",
            "v.c.voltage",
            "v.c.current",
            "v.b.range.ideal",
            "v.b.12v.voltage",
            "v.e.cabintemp",
            "v.e.temp",
            "v.e.locked",
            "m.time.utc"
        )

        /** Debug builds only: vehicle ids and metric payloads stay out of release logcat. */
        private fun debug(message: String) {
            if (BuildConfig.DEBUG) Log.d(TAG, message)
        }
    }

    override suspend fun doWork(): Result = withContext(Dispatchers.IO) {
        try {
            debug("Worker started - fetching widget data from API")

            val prefs = applicationContext.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            // The key has its own backup-excluded file (WidgetCredentialStore).
            val server = prefs.getString("flutter.widget_api_server", null)
            val apiKey = WidgetCredentialStore.readApiKey(applicationContext)

            if (server.isNullOrEmpty() || apiKey.isNullOrEmpty()) {
                debug("No API configuration found - server is MQTT-only or not configured yet. Widgets will update only when app is running.")
                // Stop waking the phone; configuring a server schedules the work again.
                OVMSWidgetProvider.syncWidgetUpdates(applicationContext)
                return@withContext Result.success() // Not a failure - just no API support
            }

            // The bare `widget_<metric>` keys describe the active vehicle; only its fetch may write them.
            val activeVehicleId = prefs.getString("flutter.active_vehicle_id", null)

            // All placed widgets, of every provider.
            val appWidgetIds = OVMSWidgetProvider.allWidgetIds(applicationContext)

            if (appWidgetIds.isEmpty()) {
                debug("No widgets placed, skipping update")
                OVMSWidgetProvider.syncWidgetUpdates(applicationContext)
                return@withContext Result.success()
            }

            val vehicleIds = mutableSetOf<String>()
            var anyFollowsActiveVehicle = false
            for (appWidgetId in appWidgetIds) {
                val configuredVehicleId = OVMSWidgetConfigActivity.getWidgetVehicleId(applicationContext, appWidgetId)
                if (configuredVehicleId != null && configuredVehicleId.isNotEmpty()) {
                    vehicleIds.add(configuredVehicleId)
                } else {
                    anyFollowsActiveVehicle = true
                }
            }

            // Widgets without a configured vehicle read the active one, so fetch it even if other
            // widgets name vehicles of their own.
            if (anyFollowsActiveVehicle && !activeVehicleId.isNullOrEmpty()) {
                vehicleIds.add(activeVehicleId)
            }

            // Skip a car deleted in the app: fetching would bring its data back. An unreadable list
            // decides nothing.
            val savedIds = try {
                WidgetVehicles.load(applicationContext)?.map { it.id }
            } catch (e: Exception) {
                null
            }
            if (savedIds != null) vehicleIds.retainAll(savedIds.toSet())

            if (vehicleIds.isEmpty()) {
                debug("No vehicle IDs found for widgets")
                return@withContext Result.success()
            }

            debug("Fetching data for ${vehicleIds.size} vehicle(s)")

            var successCount = 0
            for (vehicleId in vehicleIds) {
                val metrics = fetchMetricsFromAPI(server, apiKey, vehicleId)

                if (metrics.isNotEmpty()) {
                    debug("Fetched ${metrics.size} metrics for one vehicle")
                    saveMetricsToPreferences(
                        metrics = metrics,
                        vehicleId = vehicleId,
                        prefs = prefs,
                        alsoWriteGlobalKeys = vehicleId == activeVehicleId
                    )
                    successCount++
                } else {
                    Log.w(TAG, "No metrics received for a vehicle")
                }
            }

            updateAllWidgets()

            if (successCount > 0) {
                debug("Widget data updated successfully for $successCount vehicle(s)")
                Result.success()
            } else {
                Log.w(TAG, "Failed to fetch data for any vehicles")
                Result.failure()
            }

        } catch (e: Exception) {
            Log.e(TAG, "Error in WidgetUpdateWorker", e)
            Result.retry()
        }
    }

    private fun fetchMetricsFromAPI(server: String, apiKey: String, vehicleId: String): Map<String, String> {
        // Encode the ID as one path segment: a `/`, `..` or `?` must not send this request, which
        // carries the API key, to another path.
        if (vehicleId.isEmpty() || vehicleId == "." || vehicleId == "..") {
            Log.w(TAG, "Vehicle ID cannot be a path segment, skipping it")
            return emptyMap()
        }
        val segment = Uri.encode(vehicleId)
        val urlString = if (server.startsWith("http://") || server.startsWith("https://")) {
            "$server/api/v1/vehicles/$segment/metrics/query"
        } else {
            "https://$server/api/v1/vehicles/$segment/metrics/query"
        }

        val url = URL(urlString)
        val connection = url.openConnection() as HttpURLConnection

        try {
            connection.requestMethod = "POST"
            // The API key must not follow a redirect to another host.
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("X-API-Key", apiKey)
            connection.connectTimeout = 10000
            connection.readTimeout = 10000
            connection.doOutput = true

            val requestBody = JSONObject().apply {
                put("metric_names", JSONArray(METRIC_NAMES))
            }

            OutputStreamWriter(connection.outputStream).use { writer ->
                writer.write(requestBody.toString())
                writer.flush()
            }

            val responseCode = connection.responseCode
            debug("API response code: $responseCode")

            if (responseCode == HttpURLConnection.HTTP_OK) {
                val response = BufferedReader(InputStreamReader(connection.inputStream)).use { reader ->
                    reader.readText()
                }

                val jsonResponse = JSONObject(response)
                val metricsJson = jsonResponse.getJSONObject("metrics")

                val metrics = mutableMapOf<String, String>()
                metricsJson.keys().forEach { key ->
                    // A null is an unreported metric; getString would make it the text "null".
                    if (!metricsJson.isNull(key)) metrics[key] = metricsJson.getString(key)
                }

                return metrics
            } else {
                Log.e(TAG, "API error: $responseCode")
                return emptyMap()
            }

        } catch (e: Exception) {
            Log.e(TAG, "Error fetching from API", e)
            return emptyMap()
        } finally {
            connection.disconnect()
        }
    }

    /**
     * @param alsoWriteGlobalKeys whether to write the bare `widget_<metric>` keys too. True only for
     *   the active vehicle: a widget that follows it falls back to them.
     */
    private fun saveMetricsToPreferences(
        metrics: Map<String, String>,
        vehicleId: String,
        prefs: android.content.SharedPreferences,
        alsoWriteGlobalKeys: Boolean
    ) {
        // Same rule as the app's write: without a SOC nothing is stored, as the timestamp vouches
        // for the rest.
        if (metrics["v.b.soc"] == null) {
            debug("No SOC in the answer for one vehicle, leaving its data alone")
            return
        }

        val editor = prefs.edit()

        // An absent value removes the key; the last one must not stand under a fresh timestamp.
        fun saveValue(key: String, value: String?) {
            if (alsoWriteGlobalKeys) {
                if (value != null) editor.putString("flutter.widget_$key", value)
                else editor.remove("flutter.widget_$key")
            }
            if (value != null) editor.putString("flutter.widget_${key}_$vehicleId", value)
            else editor.remove("flutter.widget_${key}_$vehicleId")
        }

        saveValue("soc", metrics["v.b.soc"])
        saveValue("range_est", metrics["v.b.range.est"])
        saveValue("is_charging", convertBooleanValue(metrics["v.c.charging"]))
        saveValue("charge_duration_full", metrics["v.c.duration.full"])
        saveValue("battery_temp", metrics["v.b.temp"])
        saveValue("battery_power", metrics["v.b.power"])
        saveValue("charge_power", metrics["v.c.power"])
        saveValue("vehicle_on", convertBooleanValue(metrics["v.e.on"]))
        saveValue("charge_duration_soc", metrics["v.c.duration.soc"])
        saveValue("charge_limit_soc", metrics["v.c.limit.soc"])
        saveValue("speed", metrics["v.p.speed"])
        saveValue("odometer", metrics["v.p.odometer"])
        saveValue("charge_voltage", metrics["v.c.voltage"])
        saveValue("charge_current", metrics["v.c.current"])
        saveValue("range_ideal", metrics["v.b.range.ideal"])
        saveValue("voltage_12v", metrics["v.b.12v.voltage"])
        saveValue("cabin_temp", metrics["v.e.cabintemp"])
        saveValue("ambient_temp", metrics["v.e.temp"])
        saveValue("locked", convertBooleanValue(metrics["v.e.locked"]))

        // When the module reported this, for the age the widget shows. The server answers with what
        // it last heard; the timestamp below is only the fetch time.
        saveValue("data_time", moduleTimeSeconds(metrics["m.time.utc"])?.toString())

        val timestamp = (System.currentTimeMillis() / 1000).toString()
        saveValue("timestamp", timestamp)

        if (alsoWriteGlobalKeys) {
            editor.putString("flutter.widget_vehicle_id", vehicleId)
        }

        editor.apply()

        debug("Saved widget data to SharedPreferences for one vehicle")
    }

    /**
     * `m.time.utc` ("2025-01-31 12:34:56 UTC") as Unix seconds; null for anything else and for a
     * module whose clock was never set.
     */
    private fun moduleTimeSeconds(value: String?): Long? {
        val text = value?.trim()?.removeSuffix("UTC")?.trim() ?: return null
        val format = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US)
        format.timeZone = TimeZone.getTimeZone("UTC")
        format.isLenient = false
        val seconds = try {
            format.parse(text)?.time?.div(1000)
        } catch (e: ParseException) {
            null
        }
        return seconds?.takeIf { it >= OLDEST_MODULE_TIME }
    }

    private fun convertBooleanValue(value: String?): String? {
        return when (value?.lowercase()) {
            "yes", "true", "1" -> "true"
            "no", "false", "0" -> "false"
            else -> value
        }
    }

    private fun updateAllWidgets() {
        val appWidgetManager = AppWidgetManager.getInstance(applicationContext)
        val appWidgetIds = OVMSWidgetProvider.allWidgetIds(applicationContext)

        debug("Updating ${appWidgetIds.size} widgets")

        for (appWidgetId in appWidgetIds) {
            OVMSWidgetProvider.updateAppWidget(applicationContext, appWidgetManager, appWidgetId)
        }
    }
}
