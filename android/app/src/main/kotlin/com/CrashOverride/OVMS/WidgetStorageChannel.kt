package com.CrashOverride.OVMS

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * The widgets' data store, written by `WidgetStorage` in `widget_storage.dart`, one call per batch.
 *
 * Keys are strings in `FlutterSharedPreferences` under the `flutter.` prefix, where the renderers
 * and [WidgetUpdateWorker] read them. A batch is one `commit()`: a widget never sees half of it,
 * and it is on disk when the call answers, which the restart after a restore relies on
 * (MainActivity's `flushPendingPreferenceWrites`). One background thread keeps batches in order.
 */
object WidgetStorageChannel {
    private const val CHANNEL = "ovms_connect/widget_storage"
    private const val PREFS = "FlutterSharedPreferences"
    private const val PREFIX = "flutter."

    private val writer = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger, context: Context) {
        val appContext = context.applicationContext
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "apply" -> {
                    val remove = call.argument<List<String>>("remove") ?: emptyList()
                    val keys = call.argument<List<String>>("keys") ?: emptyList()
                    val values = call.argument<List<Any?>>("values") ?: emptyList()
                    if (keys.size != values.size) {
                        result.error("INVALID_ARGUMENTS", "keys and values differ in length", null)
                        return@setMethodCallHandler
                    }
                    writer.execute {
                        val ok = try {
                            val editor = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                            for (key in remove) editor.remove(PREFIX + key)
                            keys.forEachIndexed { i, key ->
                                editor.putString(PREFIX + key, values[i]?.toString() ?: "")
                            }
                            editor.commit()
                        } catch (e: Exception) {
                            Log.e("WidgetStorage", "Widget data write failed", e)
                            false
                        }
                        mainHandler.post {
                            if (ok) result.success(null)
                            else result.error("WRITE_FAILED", "Widget data could not be stored", null)
                        }
                    }
                }
                "read" -> {
                    val key = call.argument<String>("key")
                    if (key == null) {
                        result.error("INVALID_ARGUMENTS", "key is required", null)
                        return@setMethodCallHandler
                    }
                    // getString throws for a value of another type instead of answering null.
                    val value = try {
                        appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                            .getString(PREFIX + key, null)
                    } catch (_: ClassCastException) {
                        null
                    }
                    result.success(value)
                }
                else -> result.notImplemented()
            }
        }
    }
}
