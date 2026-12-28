package com.CrashOverride.OVMS

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.Spinner
import android.widget.Toast

/**
 * Chooses the vehicle and the options ([WidgetOption]) of one widget. Runs when a widget is placed
 * and again from the placed widget (`widgetFeatures="reconfigurable"`); then the stored values are
 * preloaded and the button says "Save".
 */
class OVMSWidgetConfigActivity : Activity() {

    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID
    private lateinit var vehicleSpinner: Spinner
    private lateinit var vehicles: List<WidgetVehicle>
    private val optionSpinners = mutableMapOf<WidgetOption, Spinner>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // If the user backs out, the widget is not placed.
        setResult(RESULT_CANCELED)

        setContentView(R.layout.widget_config)

        appWidgetId = intent.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        vehicleSpinner = findViewById(R.id.vehicle_spinner)
        if (!loadVehicles()) return

        val configuredVehicleId = getWidgetVehicleId(this, appWidgetId)
        val stored = WidgetOptions.read(this, appWidgetId)
        for ((option, spinnerId) in OPTION_SPINNERS) {
            val spinner = findViewById<Spinner>(spinnerId)
            spinner.adapter = adapterOf(resources.getStringArray(option.labelsRes).asList())
            val ids = resources.getStringArray(option.idsRes)
            // WidgetOptions.read gives the defaults for a new widget.
            spinner.setSelection(ids.indexOf(stored[option]).coerceAtLeast(0))
            optionSpinners[option] = spinner
        }
        // The mini widget has room for one value only.
        if (OVMSWidgetProvider.isMiniWidget(this, appWidgetId)) {
            for (id in intArrayOf(R.id.field2_label, R.id.field2_spinner, R.id.field3_label, R.id.field3_spinner)) {
                findViewById<android.view.View>(id).visibility = android.view.View.GONE
            }
        }

        // The widget's own vehicle, else the app's active one, else the first.
        val activeVehicleId = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString("flutter.active_vehicle_id", null)
        val preselected = vehicles.indexOfFirst { it.id == configuredVehicleId }
            .takeIf { it >= 0 }
            ?: vehicles.indexOfFirst { it.id == activeVehicleId }.takeIf { it >= 0 }
            ?: 0
        vehicleSpinner.setSelection(preselected)

        val confirmButton = findViewById<Button>(R.id.confirm_button)
        if (configuredVehicleId != null) confirmButton.setText(R.string.widget_config_save)
        confirmButton.setOnClickListener { save() }
    }

    /** False when the activity has finished because there is nothing to choose. */
    private fun loadVehicles(): Boolean {
        val loaded = try {
            WidgetVehicles.load(this)
        } catch (e: Exception) {
            android.util.Log.e("WidgetConfig", "Error loading vehicles", e)
            Toast.makeText(this, R.string.widget_config_load_error, Toast.LENGTH_LONG).show()
            finish()
            return false
        }

        if (loaded.isNullOrEmpty()) {
            Toast.makeText(this, R.string.widget_config_no_vehicles, Toast.LENGTH_LONG).show()
            finish()
            return false
        }

        vehicles = loaded.sortedBy { it.displayName }
        vehicleSpinner.adapter = adapterOf(vehicles.map { it.displayName })
        return true
    }

    /** The adapter must use the activity's own Context, whose theme colours the rows. */
    private fun adapterOf(labels: List<String>): ArrayAdapter<String> =
        ArrayAdapter(this, android.R.layout.simple_spinner_item, labels).apply {
            setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item)
        }

    private fun save() {
        val vehicle = vehicles.getOrNull(vehicleSpinner.selectedItemPosition)
        if (vehicle == null) {
            Toast.makeText(this, R.string.widget_config_select_prompt, Toast.LENGTH_SHORT).show()
            return
        }

        val values = optionSpinners.mapValues { (option, spinner) ->
            resources.getStringArray(option.idsRes).getOrNull(spinner.selectedItemPosition) ?: option.default
        }
        saveWidgetVehicleId(appWidgetId, vehicle.id)
        WidgetOptions.write(this, appWidgetId, WidgetOptions(values))

        OVMSWidgetProvider.updateAppWidget(this, AppWidgetManager.getInstance(this), appWidgetId)

        val resultValue = Intent().apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
        }
        setResult(RESULT_OK, resultValue)
        finish()
    }

    private fun saveWidgetVehicleId(widgetId: Int, vehicleId: String) {
        val prefs = getSharedPreferences(WIDGET_PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(getWidgetVehicleIdKey(widgetId), vehicleId).apply()
    }

    companion object {
        const val WIDGET_PREFS_NAME = "com.CrashOverride.OVMS.widget"

        /** Each option's Spinner in widget_config.xml, in form order. */
        private val OPTION_SPINNERS = listOf(
            WidgetOption.FIELD1 to R.id.field1_spinner,
            WidgetOption.FIELD2 to R.id.field2_spinner,
            WidgetOption.FIELD3 to R.id.field3_spinner,
            WidgetOption.SOC_STYLE to R.id.soc_style_spinner,
            WidgetOption.RANGE_VARIANT to R.id.range_variant_spinner,
            WidgetOption.THEME to R.id.theme_spinner,
            WidgetOption.OPACITY to R.id.opacity_spinner,
            WidgetOption.ACCENT to R.id.accent_spinner,
            WidgetOption.TAP to R.id.tap_spinner
        )

        fun getWidgetVehicleIdKey(widgetId: Int): String {
            return "widget_vehicle_id_$widgetId"
        }

        fun getWidgetVehicleId(context: Context, widgetId: Int): String? {
            val prefs = context.getSharedPreferences(WIDGET_PREFS_NAME, Context.MODE_PRIVATE)
            return prefs.getString(getWidgetVehicleIdKey(widgetId), null)
        }

        fun deleteWidgetVehicleId(context: Context, widgetId: Int) {
            val prefs = context.getSharedPreferences(WIDGET_PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().remove(getWidgetVehicleIdKey(widgetId)).apply()
        }
    }
}
