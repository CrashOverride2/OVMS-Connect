package com.CrashOverride.OVMS

import android.content.Context
import android.util.Log

/**
 * The API key for the widgets' background refresh. It grants remote control of the vehicle, so it
 * has its own preference file, which `data_extraction_rules.xml` and `backup_rules.xml` exclude
 * from cloud backup and device transfer.
 *
 * Not in the Keystore-backed store (`SecureCredentialStore` in Dart): [WidgetUpdateWorker] runs
 * without a Flutter engine and would have to reimplement the plugin's cipher.
 */
object WidgetCredentialStore {
    private const val TAG = "WidgetCredentialStore"

    /** File name, without `.xml`. Must match the two backup rule files. */
    const val PREFS_NAME = "ovms_widget_credentials"

    private const val KEY_API_KEY = "widget_api_key"

    /** Where older app versions stored the key. */
    private const val LEGACY_PREFS_NAME = "FlutterSharedPreferences"
    private const val LEGACY_KEY_API_KEY = "flutter.widget_api_key"

    /** Writes [apiKey], or clears the entry when it is null or empty. */
    fun saveApiKey(context: Context, apiKey: String?) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val editor = prefs.edit()
        if (apiKey.isNullOrEmpty()) {
            editor.remove(KEY_API_KEY)
        } else {
            editor.putString(KEY_API_KEY, apiKey)
        }
        // commit(), not apply(): Dart removes the plaintext copy as soon as this returns.
        editor.commit()
    }

    /**
     * The API key, or null when none is provisioned. Falls back to the legacy location, so widgets
     * keep refreshing between an app update and the first launch, which migrates the key.
     */
    fun readApiKey(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val apiKey = prefs.getString(KEY_API_KEY, null)
        if (!apiKey.isNullOrEmpty()) return apiKey

        val legacy = context
            .getSharedPreferences(LEGACY_PREFS_NAME, Context.MODE_PRIVATE)
            .getString(LEGACY_KEY_API_KEY, null)
        if (!legacy.isNullOrEmpty()) {
            Log.d(TAG, "Using legacy API key location; app has not migrated yet")
        }
        return legacy
    }
}
