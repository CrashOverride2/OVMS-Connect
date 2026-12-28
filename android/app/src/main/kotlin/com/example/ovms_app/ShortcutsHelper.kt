package com.example.ovms_app

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.net.Uri
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

/** Creates the Android shortcuts (dynamic and pinned) that run OVMS commands. */
class ShortcutsHelper(private val context: Context) {

    companion object {
        private const val MAX_SHORTCUTS = 4
        private const val SHORTCUT_ID_PREFIX = "ovms_command_"
        private const val SHORTCUT_FONT_PATH = "flutter_assets/assets/fonts/MaterialSymbolsRounded-Regular.ttf"
    }

    /** Replaces the dynamic shortcuts with the first [MAX_SHORTCUTS] commands. */
    fun updateShortcuts(commands: List<CommandShortcut>) {
        val shortcuts = commands.take(MAX_SHORTCUTS).mapIndexed { index, command ->
            createShortcut(command, index)
        }

        ShortcutManagerCompat.removeAllDynamicShortcuts(context)
        ShortcutManagerCompat.addDynamicShortcuts(context, shortcuts)
    }

    private fun createShortcut(command: CommandShortcut, index: Int): ShortcutInfoCompat {
        val intent = context.commandIntent(command.buildDeepLink())

        return ShortcutInfoCompat.Builder(context, "${SHORTCUT_ID_PREFIX}${index}")
            .setShortLabel(command.shortLabel)
            .setLongLabel(command.longLabel ?: command.shortLabel)
            .setIcon(IconCompat.createWithResource(context, android.R.drawable.ic_menu_send))
            .setIntent(intent)
            .build()
    }

    fun clearShortcuts() {
        ShortcutManagerCompat.removeAllDynamicShortcuts(context)
    }

    /** Asks the launcher to pin a shortcut; false when pinning is unsupported or refused. */
    fun requestPinShortcut(command: CommandShortcut): Boolean {
        android.util.Log.d("ShortcutsHelper", "Requesting to pin shortcut: ${command.shortLabel}")

        if (!ShortcutManagerCompat.isRequestPinShortcutSupported(context)) {
            android.util.Log.w("ShortcutsHelper", "Pinned shortcuts are not supported on this device")
            return false
        }

        val shortcut = createPinnedShortcut(command)
        val result = ShortcutManagerCompat.requestPinShortcut(context, shortcut, null)
        android.util.Log.d("ShortcutsHelper", "Pin shortcut request result: $result")
        return result
    }

    private fun createPinnedShortcut(command: CommandShortcut): ShortcutInfoCompat {
        android.util.Log.d("ShortcutsHelper", "Creating pinned shortcut: ${command.shortLabel}, iconCodepoint: ${command.iconCodepoint}")

        val intent = context.commandIntent(command.buildDeepLink())

        val builder = ShortcutInfoCompat.Builder(context, "pinned_${System.currentTimeMillis()}")
            .setShortLabel(command.shortLabel)
            .setLongLabel(command.longLabel ?: command.shortLabel)
            .setIntent(intent)

        val icon = if (command.iconCodepoint != null) {
            android.util.Log.d("ShortcutsHelper", "Icon codepoint provided: ${command.iconCodepoint}, attempting to create custom icon")
            val bitmap = createMaterialIconBitmap(command.iconCodepoint, command.shortLabel)
            if (bitmap != null) {
                android.util.Log.d("ShortcutsHelper", "Custom icon bitmap created successfully")
                IconCompat.createWithBitmap(bitmap)
            } else {
                android.util.Log.w("ShortcutsHelper", "Failed to create custom icon bitmap, using app launcher icon")
                IconCompat.createWithResource(context, com.CrashOverride.OVMS.R.mipmap.ic_launcher)
            }
        } else {
            android.util.Log.d("ShortcutsHelper", "No icon codepoint provided, using app launcher icon")
            IconCompat.createWithResource(context, com.CrashOverride.OVMS.R.mipmap.ic_launcher)
        }

        builder.setIcon(icon)
        android.util.Log.d("ShortcutsHelper", "Pinned shortcut created successfully")
        return builder.build()
    }

    /** Draws a Material Symbols glyph as an icon bitmap; null on failure. */
    private fun createMaterialIconBitmap(codepointHex: String, label: String): android.graphics.Bitmap? {
        return try {
            android.util.Log.d("ShortcutsHelper", "Creating icon bitmap for codepoint: $codepointHex, label: $label")

            val size = 192 // Adaptive icon size in dp
            val density = context.resources.displayMetrics.density
            val pixelSize = (size * density).toInt()

            android.util.Log.d("ShortcutsHelper", "Bitmap size: ${pixelSize}px")

            val bitmap = android.graphics.Bitmap.createBitmap(pixelSize, pixelSize, android.graphics.Bitmap.Config.ARGB_8888)
            val canvas = android.graphics.Canvas(bitmap)

            val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG)
            paint.color = 0xFF1976D2.toInt() // Primary blue color
            canvas.drawCircle(pixelSize / 2f, pixelSize / 2f, pixelSize / 2f, paint)

            android.util.Log.d("ShortcutsHelper", "Background circle drawn")

            android.util.Log.d("ShortcutsHelper", "Loading font from: $SHORTCUT_FONT_PATH")

            var typeface = try {
                android.graphics.Typeface.createFromAsset(context.assets, SHORTCUT_FONT_PATH)
            } catch (e: Exception) {
                android.util.Log.e("ShortcutsHelper", "Failed to load font from $SHORTCUT_FONT_PATH", e)
                null
            }

            if (typeface == null) {
                android.util.Log.w("ShortcutsHelper", "Primary font missing, falling back to default typeface")
                typeface = android.graphics.Typeface.DEFAULT
            }

            android.util.Log.d("ShortcutsHelper", "Primary font loaded, checking glyph availability")

            paint.color = android.graphics.Color.WHITE
            paint.textSize = pixelSize * 0.5f
            paint.textAlign = android.graphics.Paint.Align.CENTER
            paint.typeface = typeface

            val hexString = if (codepointHex.startsWith("0x", ignoreCase = true)) {
                codepointHex.substring(2)
            } else {
                codepointHex
            }

            val codepoint = hexString.toIntOrNull(16)
            if (codepoint == null) {
                android.util.Log.e("ShortcutsHelper", "Invalid codepoint hex: $codepointHex (cleaned: $hexString)")
                return null
            }
            android.util.Log.d("ShortcutsHelper", "Parsed codepoint: 0x${codepoint.toString(16)} (decimal: $codepoint)")

            val iconChar = String(Character.toChars(codepoint))
            android.util.Log.d("ShortcutsHelper", "Icon character: $iconChar")

            val textBounds = android.graphics.Rect()
            paint.getTextBounds(iconChar, 0, iconChar.length, textBounds)
            val x = pixelSize / 2f
            val y = pixelSize / 2f - textBounds.exactCenterY()

            android.util.Log.d("ShortcutsHelper", "Drawing icon at position ($x, $y)")
            canvas.drawText(iconChar, x, y, paint)

            android.util.Log.d("ShortcutsHelper", "Icon bitmap created successfully")
            bitmap
        } catch (e: Exception) {
            android.util.Log.e("ShortcutsHelper", "Failed to create icon bitmap for codepoint $codepointHex", e)
            null
        }
    }

    /** One command to offer as a shortcut. */
    data class CommandShortcut(
        val shortLabel: String,
        val longLabel: String? = null,
        val vehicleId: String? = null,
        val commandName: String? = null,
        val commandString: String? = null,
        val pin: String? = null,
        val iconCodepoint: String? = null,
        /** Signature over the link's content; see ShortcutTokenService (Dart). The token itself is
         *  never put in. */
        val sig: String? = null
    ) {
        /** Uri.Builder percent-encodes every value: `&`, `#`, `+` or a space in a vehicle id, command
         *  name or PIN must not cut or change the link. Dart's `uri.queryParameters` decodes them. */
        fun buildDeepLink(): Uri {
            val builder = Uri.Builder().scheme("ovmsconnect").authority("execute")
            vehicleId?.let { builder.appendQueryParameter("vehicle", it) }
            commandName?.let { builder.appendQueryParameter("commandName", it) }
            commandString?.let { builder.appendQueryParameter("command", it) }
            pin?.let { builder.appendQueryParameter("pin", it) }
            sig?.let { builder.appendQueryParameter("sig", it) }
            builder.appendQueryParameter("background", "true") // Always execute in background
            return builder.build()
        }
    }
}

/**
 * The intent a command shortcut fires. `CLEAR_TOP` with `SINGLE_TOP` hands the link to the running
 * activity's `onNewIntent`; `FLAG_ACTIVITY_CLEAR_TASK` would restart the app and drop its
 * connection on every tap.
 *
 * It names MainActivity explicitly: any app may claim the `ovmsconnect://` scheme, which cannot be
 * verified, and the link carries the PIN and the signature.
 */
internal fun Context.commandIntent(link: Uri): Intent = Intent(Intent.ACTION_VIEW).apply {
    component = ComponentName(this@commandIntent, com.CrashOverride.OVMS.MainActivity::class.java)
    data = link
    flags = Intent.FLAG_ACTIVITY_NEW_TASK or
        Intent.FLAG_ACTIVITY_CLEAR_TOP or
        Intent.FLAG_ACTIVITY_SINGLE_TOP
}

/** Pinned and dynamic shortcuts both, by id: a shortcut can be either. */
private fun ShortcutManager.allCommandShortcuts(): List<ShortcutInfo> =
    (pinnedShortcuts + dynamicShortcuts)
        .distinctBy { it.id }
        .filter { shortcut ->
            val intent = shortcut.intent
            intent != null && intent.action == Intent.ACTION_VIEW &&
                intent.data?.scheme == "ovmsconnect"
        }

/**
 * Re-issues the intent of every command shortcut that carries `FLAG_ACTIVITY_CLEAR_TASK` or names
 * no component (see [commandIntent]), as a pinned shortcut keeps its intent until updated. The
 * link stays; re-signing is the Dart side's ([updateShortcutLinks]). `updateShortcuts` replaces
 * only the given fields, so label and icon stay. On failure a shortcut is left as it was.
 */
fun Context.refreshPinnedShortcutIntents() {
    try {
        val manager = getSystemService(ShortcutManager::class.java) ?: return
        val stale = manager.allCommandShortcuts().mapNotNull { shortcut ->
            val intent = shortcut.intent ?: return@mapNotNull null
            val link = intent.data ?: return@mapNotNull null
            val restarts = (intent.flags and Intent.FLAG_ACTIVITY_CLEAR_TASK) != 0
            if (!restarts && intent.component != null) return@mapNotNull null
            ShortcutInfo.Builder(this, shortcut.id)
                .setIntent(commandIntent(link))
                .build()
        }
        if (stale.isNotEmpty()) {
            val updated = manager.updateShortcuts(stale)
            android.util.Log.d("ShortcutsHelper", "Re-issued ${stale.size} shortcut intent(s): $updated")
        }
    } catch (e: Exception) {
        android.util.Log.w("ShortcutsHelper", "Could not refresh pinned shortcuts: ${e.message}")
    }
}

/** Every command shortcut as `{id, link}`, for `ShortcutsManagerService.upgradeLegacyShortcuts`. */
fun Context.commandShortcutLinks(): List<Map<String, String>> {
    val manager = getSystemService(ShortcutManager::class.java) ?: return emptyList()
    return manager.allCommandShortcuts().mapNotNull { shortcut ->
        val link = shortcut.intent?.data ?: return@mapNotNull null
        mapOf("id" to shortcut.id, "link" to link.toString())
    }
}

/**
 * Replaces the link of each shortcut in [links] (id → link); label and icon stay. Returns how many
 * were given to the system.
 */
fun Context.updateShortcutLinks(links: Map<String, String>): Int {
    val manager = getSystemService(ShortcutManager::class.java) ?: return 0
    val known = manager.allCommandShortcuts().map { it.id }.toSet()
    val updates = links.filterKeys { it in known }.map { (id, link) ->
        ShortcutInfo.Builder(this, id)
            .setIntent(commandIntent(Uri.parse(link)))
            .build()
    }
    if (updates.isEmpty()) return 0
    val updated = manager.updateShortcuts(updates)
    android.util.Log.d("ShortcutsHelper", "Re-signed ${updates.size} shortcut link(s): $updated")
    return updates.size
}

/** Replaces the dynamic shortcuts with [commandsData] from Flutter. */
fun Context.createOVMSShortcuts(commandsData: List<Map<String, String>>) {
    val helper = ShortcutsHelper(this)
    val shortcuts = commandsData.mapNotNull { data ->
        val shortLabel = data["shortLabel"] ?: return@mapNotNull null
        ShortcutsHelper.CommandShortcut(
            shortLabel = shortLabel,
            longLabel = data["longLabel"],
            vehicleId = data["vehicleId"],
            commandName = data["commandName"],
            commandString = data["commandString"],
            pin = data["pin"],
            iconCodepoint = data["iconCodepoint"],
            sig = data["sig"]
        )
    }
    helper.updateShortcuts(shortcuts)
}

/** Pins one shortcut from Flutter's [commandData]; true if the request was accepted. */
fun Context.createPinnedOVMSShortcut(commandData: Map<String, String>): Boolean {
    // Logcat is readable by adb and crash collectors: omit PIN and signature, and log the raw
    // command by length only, as it can carry a secret (`config set modem pincode 1234`).
    val loggable = commandData
        .filterKeys { it != "pin" && it != "sig" && it != "token" }
        .mapValues { (key, value) ->
            if (key == "commandString") "<${value.length} chars>" else value
        }
    android.util.Log.d("ShortcutsHelper", "createPinnedOVMSShortcut called with data: $loggable")

    val helper = ShortcutsHelper(this)
    val shortLabel = commandData["shortLabel"]
    if (shortLabel == null) {
        android.util.Log.e("ShortcutsHelper", "No shortLabel provided in command data")
        return false
    }

    val iconCodepoint = commandData["iconCodepoint"]
    android.util.Log.d("ShortcutsHelper", "Icon codepoint from Flutter: $iconCodepoint")

    val shortcut = ShortcutsHelper.CommandShortcut(
        shortLabel = shortLabel,
        longLabel = commandData["longLabel"],
        vehicleId = commandData["vehicleId"],
        commandName = commandData["commandName"],
        commandString = commandData["commandString"],
        pin = commandData["pin"],
        iconCodepoint = iconCodepoint,
        sig = commandData["sig"]
    )

    return helper.requestPinShortcut(shortcut)
}
