package com.CrashOverride.OVMS

import android.content.Intent
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiNetworkSpecifier
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import com.example.ovms_app.commandShortcutLinks
import com.example.ovms_app.createPinnedOVMSShortcut
import com.example.ovms_app.refreshPinnedShortcutIntents
import com.example.ovms_app.updateShortcutLinks
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketTimeoutException
import java.security.SecureRandom
import java.util.Collections

class MainActivity : FlutterActivity() {
    companion object {
        /** Added in API 37; a literal so this compiles against older SDKs. */
        private const val LOCAL_NETWORK_PERMISSION = "android.permission.ACCESS_LOCAL_NETWORK"
        private const val LOCAL_NETWORK_PERMISSION_REQUEST = 8021

        /** How long requestNetwork may hold a WifiNetworkSpecifier request open; generous because
         *  the OS dialog needs the user. The watchdog adds a grace and releases the request if not
         *  even onUnavailable arrives. */
        private const val WIFI_REQUEST_TIMEOUT_MS = 45_000

        /** Required on each connection's first request head (WifiConnectService.relaySecretHeader),
         *  case-insensitive. */
        private const val RELAY_SECRET_HEADER = "X-OVMS-Relay"

        /** Bound on that first request head, terminator included. The app's are a few hundred bytes. */
        private const val RELAY_MAX_HEAD_BYTES = 16 * 1024

        /** Total time for the first request head, not per read, so a trickle cannot hold a thread. */
        private const val RELAY_HEAD_TIMEOUT_MS = 5_000L
    }

    private val CHANNEL = "com.crashoverride.ovms/deeplink"
    private val SHORTCUTS_CHANNEL = "com.ovms.connect/shortcuts_manager"
    private val NETWORK_METHOD_CHANNEL = "ovms_connect/network"
    private val NETWORK_EVENT_CHANNEL = "ovms_connect/network_events"
    private val WIFI_METHOD_CHANNEL = "ovms_connect/wifi"
    private val WIDGET_CREDENTIALS_CHANNEL = "ovms_connect/widget_credentials"
    private val LIFECYCLE_CHANNEL = "com.crashoverride.ovms/lifecycle"

    private var methodChannel: MethodChannel? = null
    private var shortcutsChannel: MethodChannel? = null
    private var pendingUri: String? = null

    private var networkCallback: ConnectivityManager.NetworkCallback? = null
    private var networkEventSink: EventChannel.EventSink? = null

    // Every internet-capable network currently up. NetworkCallback reports per network: leaving
    // WiFi range fires onLost(wifi) and nothing for the still connected cellular network, so
    // "offline" may only be reported when this set is empty.
    private val availableNetworks = mutableSetOf<Network>()

    // Callback of the app-scoped WiFi connection to the module AP; unregistering it tears the
    // connection down.
    private var wifiConnectCallback: ConnectivityManager.NetworkCallback? = null

    // Serial of the current connectToWifi attempt. Callbacks capture their serial and do nothing
    // once it is stale: ConnectivityManager delivers them on a binder thread, so an old attempt's
    // event can reach the main thread after the next one started, and would answer that request
    // false, stop its relay and unbind the process.
    private var wifiAttempt = 0

    // SSID [moduleNetwork] belongs to. A second request for the same access point reuses the live
    // network: a fresh request racing the teardown makes the OS silently swallow its dialog.
    private var moduleSsid: String? = null

    // Releases the request if no callback comes (unanswered OS dialog, request dropped by an OEM;
    // requestNetwork's own timeout may not fire), so the next attempt starts clean.
    private var wifiWatchdog: Runnable? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    private val connectivity: ConnectivityManager by lazy {
        getSystemService(ConnectivityManager::class.java)
    }

    // Android 17 Local Network Protection: held while the dialog is up, so the Dart side gets the
    // answer.
    private var localNetworkPermissionResult: MethodChannel.Result? = null

    // Reply of the current connectToWifi call, kept so a superseded or torn-down request is
    // answered instead of leaving the Dart future hanging.
    private var wifiConnectResult: MethodChannel.Result? = null

    /** Answers the pending connectToWifi reply exactly once. Main thread only. */
    private fun finishWifiConnect(connected: Boolean) {
        val pending = wifiConnectResult ?: return
        wifiConnectResult = null
        try { pending.success(connected) } catch (_: Exception) {}
    }

    private fun cancelWifiWatchdog() {
        wifiWatchdog?.let { mainHandler.removeCallbacks(it) }
        wifiWatchdog = null
    }

    /** Drops the current request and its callback, which tears the AP network down. Main thread
     *  only, never from [onAvailable]: the network stays up only while the callback is registered. */
    private fun releaseWifiRequest() {
        cancelWifiWatchdog()
        wifiConnectCallback?.let {
            try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {}
        }
        wifiConnectCallback = null
    }

    // The app-scoped AP network. Do NOT bindProcessToNetwork: it would route all app traffic (map
    // tiles, cloud APIs) over the internet-less AP. Only the relay sockets are bound to it.
    @Volatile private var moduleNetwork: Network? = null

    // Loopback TCP relay: Dart talks to 127.0.0.1:<port>, the relay forwards over the AP network.
    // Any app on the phone can reach loopback, so a connection must carry the session's secret in
    // its first request head (readAuthorizedHead).
    private var relayServer: ServerSocket? = null
    private var relayThread: Thread? = null
    private val relaySockets: MutableSet<Socket> =
        Collections.synchronizedSet(mutableSetOf<Socket>())

    // Why the relay's last upstream connect failed; read over the method channel, because users
    // cannot supply logcat.
    @Volatile private var lastRelayError: String? = null

    // MUST be the IPv4 loopback: Dart connects to 127.0.0.1. InetAddress.getLoopbackAddress()
    // always returns ::1 on Android, and a socket bound to that refuses 127.0.0.1 (ECONNREFUSED,
    // with no error in the relay).
    private val loopbackV4: InetAddress =
        InetAddress.getByAddress(byteArrayOf(127, 0, 0, 1))

    private fun stopRelay() {
        try { relayServer?.close() } catch (_: Exception) {}
        relayServer = null
        relayThread = null
        synchronized(relaySockets) {
            for (s in relaySockets) {
                try { s.close() } catch (_: Exception) {}
            }
            relaySockets.clear()
        }
    }

    /** 128 random bits, hex, new per relay: every app on the phone can reach the loopback port, and
     *  through it a factory module whose /api/execute takes no password. */
    private fun newRelaySecret(): String {
        val bytes = ByteArray(16)
        SecureRandom().nextBytes(bytes)
        return bytes.joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }

    private fun constantTimeEquals(a: String, b: String): Boolean {
        val x = a.toByteArray(Charsets.ISO_8859_1)
        val y = b.toByteArray(Charsets.ISO_8859_1)
        var diff = x.size xor y.size
        for (i in 0 until maxOf(x.size, y.size)) {
            val p = if (i < x.size) x[i].toInt() else 0
            val q = if (i < y.size) y[i].toInt() else 0
            diff = diff or (p xor q)
        }
        return diff == 0
    }

    /** Reads [client]'s first request head (up to the blank line), which must carry exactly one
     *  [RELAY_SECRET_HEADER] line naming [secret].
     *  Returns the head without that line plus whatever was read past it, to be written upstream as
     *  is; null means close the connection: no blank line within [RELAY_MAX_HEAD_BYTES] or
     *  [RELAY_HEAD_TIMEOUT_MS], end of stream, read error, header missing, repeated or wrong.
     *  Only this head is checked; the rest (body, websocket frames, kept-alive requests) is piped
     *  unread. The app's clients open one connection per request. */
    private fun readAuthorizedHead(client: Socket, secret: String): ByteArray? {
        val buf = ByteArray(RELAY_MAX_HEAD_BYTES)
        var len = 0
        var headEnd = -1
        val deadline = SystemClock.elapsedRealtime() + RELAY_HEAD_TIMEOUT_MS
        try {
            val input = client.getInputStream()
            while (headEnd < 0) {
                if (len == buf.size) return null
                val remaining = deadline - SystemClock.elapsedRealtime()
                if (remaining <= 0) return null
                client.soTimeout = remaining.toInt()
                val n = input.read(buf, len, buf.size - len)
                if (n < 0) return null
                var i = maxOf(0, len - 3)
                len += n
                while (i + 4 <= len) {
                    if (buf[i] == '\r'.code.toByte() && buf[i + 1] == '\n'.code.toByte() &&
                        buf[i + 2] == '\r'.code.toByte() && buf[i + 3] == '\n'.code.toByte()) {
                        headEnd = i + 4
                        break
                    }
                    i++
                }
            }
            // A quiet websocket must not time out in the pipe.
            client.soTimeout = 0
        } catch (_: SocketTimeoutException) {
            return null
        } catch (_: java.io.IOException) {
            return null
        }
        // ISO-8859-1 maps bytes to chars 1:1, so the kept lines reach the module unchanged.
        val head = String(buf, 0, headEnd - 4, Charsets.ISO_8859_1)
        val kept = StringBuilder(head.length + 4)
        var presented: String? = null
        var count = 0
        for ((index, line) in head.split("\r\n").withIndex()) {
            val colon = line.indexOf(':')
            if (index > 0 && colon > 0 &&
                line.substring(0, colon).equals(RELAY_SECRET_HEADER, ignoreCase = true)) {
                count++
                presented = line.substring(colon + 1).trim()
                continue
            }
            kept.append(line).append("\r\n")
        }
        kept.append("\r\n")
        val value = presented
        if (count != 1 || value == null || !constantTimeEquals(value, secret)) return null
        return kept.toString().toByteArray(Charsets.ISO_8859_1) + buf.copyOfRange(headEnd, len)
    }

    /** Starts the loopback relay to [targetHost]:[targetPort] over [network]; returns its local port
     *  and the secret every connection must present ([readAuthorizedHead]). */
    private fun startRelay(network: Network, targetHost: String, targetPort: Int): Map<String, Any> {
        stopRelay()
        val secret = newRelaySecret()
        val server = ServerSocket(0, 8, loopbackV4)
        relayServer = server
        val thread = Thread {
            while (!server.isClosed) {
                val client = try { server.accept() } catch (_: Exception) { break }
                relaySockets.add(client)
                Thread relayConnection@{
                    var upstream: Socket? = null
                    try {
                        // Checked before anything reaches the module's network: without the
                        // secret it is another app on the phone.
                        val head = readAuthorizedHead(client, secret)
                        if (head == null) {
                            lastRelayError = "refused a local connection without the relay secret"
                            Log.d("MainActivity", "WiFi relay: refused a connection without the relay secret")
                            try { client.close() } catch (_: Exception) {}
                            return@relayConnection
                        }
                        // Bounded connect: a dropped SYN would block this thread for the OS
                        // default (~2 min), long after the Dart probe timed out.
                        upstream = network.socketFactory.createSocket()
                        relaySockets.add(upstream)
                        upstream.connect(InetSocketAddress(targetHost, targetPort), 3000)
                        Log.d("MainActivity", "WiFi relay: upstream connected to $targetHost:$targetPort")
                        upstream.getOutputStream().apply {
                            write(head)
                            flush()
                        }
                        val pump = { input: java.io.InputStream, output: java.io.OutputStream ->
                            val buf = ByteArray(16384)
                            try {
                                while (true) {
                                    val n = input.read(buf)
                                    if (n < 0) break
                                    output.write(buf, 0, n)
                                    output.flush()
                                }
                            } catch (_: Exception) {}
                            try { client.close() } catch (_: Exception) {}
                            try { upstream?.close() } catch (_: Exception) {}
                        }
                        val up = Thread { pump(client.getInputStream(), upstream.getOutputStream()) }
                        up.isDaemon = true
                        up.start()
                        pump(upstream.getInputStream(), client.getOutputStream())
                        up.join(2000)
                    } catch (e: Exception) {
                        lastRelayError = e.toString()
                        Log.d("MainActivity", "WiFi relay connection failed: $e")
                        try { client.close() } catch (_: Exception) {}
                        try { upstream?.close() } catch (_: Exception) {}
                    } finally {
                        relaySockets.remove(client)
                        upstream?.let { relaySockets.remove(it) }
                    }
                }.apply { isDaemon = true }.start()
            }
        }
        thread.isDaemon = true
        relayThread = thread
        thread.start()
        Log.d("MainActivity", "WiFi relay listening on ${server.inetAddress.hostAddress}:${server.localPort} -> $targetHost:$targetPort")
        return mapOf("port" to server.localPort, "secret" to secret)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Must run before the plugin replays its buffered push events: drops those a headless engine
        // has already shown, and keeps headless engines from starting until this engine's plugin is
        // superseded or detached (OvmsUnifiedPushService.kt).
        UnifiedPushEngines.activityEngineAttached(flutterEngine)

        val connectivityManager = connectivity

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialUri" -> {
                    result.success(pendingUri)
                    pendingUri = null
                }
                else -> result.notImplemented()
            }
        }

        shortcutsChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHORTCUTS_CHANNEL)
        shortcutsChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "createHomeScreenShortcut" -> {
                    try {
                        @Suppress("UNCHECKED_CAST")
                        val commandData = call.arguments as? Map<String, String>
                        if (commandData == null) {
                            result.error("INVALID_ARGUMENTS", "Command data is required", null)
                            return@setMethodCallHandler
                        }
                        val success = applicationContext.createPinnedOVMSShortcut(commandData)
                        if (success) {
                            result.success(true)
                        } else {
                            result.error("NOT_SUPPORTED", "Pinned shortcuts are not supported on this device", null)
                        }
                    } catch (e: Exception) {
                        Log.e("MainActivity", "Error creating shortcut", e)
                        result.error("ERROR", e.message ?: "Unknown error", null)
                    }
                }
                // Links of every command shortcut, for re-signing legacy ones (ShortcutsManagerService).
                "getShortcutLinks" -> {
                    try {
                        result.success(applicationContext.commandShortcutLinks())
                    } catch (e: Exception) {
                        Log.e("MainActivity", "Error reading shortcut links", e)
                        result.error("ERROR", e.message ?: "Unknown error", null)
                    }
                }
                "updateShortcutLinks" -> {
                    try {
                        @Suppress("UNCHECKED_CAST")
                        val links = call.arguments as? Map<String, String>
                        if (links == null) {
                            result.error("INVALID_ARGUMENTS", "Links are required", null)
                            return@setMethodCallHandler
                        }
                        result.success(applicationContext.updateShortcutLinks(links))
                    } catch (e: Exception) {
                        Log.e("MainActivity", "Error updating shortcut links", e)
                        result.error("ERROR", e.message ?: "Unknown error", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // API key for the widget's background refresh. Kept out of FlutterSharedPreferences (and so
        // out of cloud backup) in a file only this app and WidgetUpdateWorker read.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CREDENTIALS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveApiKey" -> {
                        try {
                            WidgetCredentialStore.saveApiKey(
                                applicationContext,
                                call.argument<String>("apiKey")
                            )
                            // The server URL is written just before the key, so the background refresh
                            // can start now (or stop, for a cleared key).
                            OVMSWidgetProvider.syncWidgetUpdates(applicationContext)
                            result.success(true)
                        } catch (e: Exception) {
                            Log.e("MainActivity", "Error saving widget API key", e)
                            result.error("ERROR", e.message ?: "Unknown error", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // The widgets' data, one call per write.
        WidgetStorageChannel.register(flutterEngine.dartExecutor.binaryMessenger, this)

        // Process exit for the Dart side (AppRestart). "restart" follows a restored configuration, as
        // Dart cannot reset every static it seeded: the launcher activity is scheduled in a fresh task
        // first, then this process exits. "quit" is the factory reset's exit, with no task scheduled.
        // Both call flushPendingPreferenceWrites first.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LIFECYCLE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "restart" -> {
                        val component = packageManager
                            .getLaunchIntentForPackage(packageName)?.component
                        if (component == null) {
                            result.error("NO_LAUNCHER", "No launcher activity", null)
                            return@setMethodCallHandler
                        }
                        flushPendingPreferenceWrites()
                        startActivity(Intent.makeRestartActivityTask(component))
                        result.success(null)
                        Runtime.getRuntime().exit(0)
                    }
                    "quit" -> {
                        flushPendingPreferenceWrites()
                        result.success(null)
                        Runtime.getRuntime().exit(0)
                    }
                    // UnifiedPush is initialised in Dart: this engine's plugin collects push events
                    // from here on, unless a newer activity engine's already does.
                    "unifiedPushReady" -> {
                        UnifiedPushEngines.activityCollects(flutterEngine)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        // One-time check for an internet-capable network. Do NOT require NET_CAPABILITY_VALIDATED: on
        // weak WiFi the OS drops and re-adds it with each captive-portal probe, causing connectivity
        // flapping. The MQTT layer treats this as advisory and relies on its keepalive.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NETWORK_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasValidatedInternet" -> {
                        val network = connectivityManager.activeNetwork
                        val caps = connectivityManager.getNetworkCapabilities(network)
                        val hasInternet = caps != null &&
                            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        result.success(hasInternet)
                    }
                    else -> result.notImplemented()
                }
            }

        // Ongoing changes of the same signal.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NETWORK_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    networkEventSink = events

                    val request = NetworkRequest.Builder()
                        .addCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                        .build()

                    val mainHandler = Handler(Looper.getMainLooper())

                    // Report the aggregate: a single onLost during a WiFi→cellular handover is no
                    // outage.
                    fun emitAggregate() {
                        val hasAny = synchronized(availableNetworks) {
                            availableNetworks.isNotEmpty()
                        }
                        mainHandler.post { networkEventSink?.success(hasAny) }
                    }

                    networkCallback = object : ConnectivityManager.NetworkCallback() {
                        override fun onAvailable(network: Network) {
                            synchronized(availableNetworks) { availableNetworks.add(network) }
                            emitAggregate()
                        }

                        override fun onLost(network: Network) {
                            synchronized(availableNetworks) { availableNetworks.remove(network) }
                            emitAggregate()
                        }
                    }

                    synchronized(availableNetworks) { availableNetworks.clear() }
                    connectivityManager.registerNetworkCallback(request, networkCallback!!)

                    // Emit the current state on listen (main thread) and seed the set, so an onLost
                    // of a network that was already up is counted correctly.
                    val seeded = connectivityManager.allNetworks.filter { net ->
                        connectivityManager.getNetworkCapabilities(net)
                            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
                    }
                    synchronized(availableNetworks) { availableNetworks.addAll(seeded) }
                    networkEventSink?.success(seeded.isNotEmpty())
                }

                override fun onCancel(arguments: Any?) {
                    networkCallback?.let {
                        try {
                            connectivityManager.unregisterNetworkCallback(it)
                        } catch (e: Exception) {
                            Log.e("MainActivity", "Error unregistering network callback", e)
                        }
                    }
                    networkCallback = null
                    networkEventSink = null
                    synchronized(availableNetworks) { availableNetworks.clear() }
                }
            })

        // Direct WiFi connection to the module AP through WifiNetworkSpecifier (API 29+): the OS shows
        // a connect dialog and the network stays app-scoped. The process is not bound to it, only the
        // relay sockets are ("startRelay"; "bindProcess" is the fallback).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIFI_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "connectToWifi" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                            result.error("UNSUPPORTED", "Requires Android 10+", null)
                            return@setMethodCallHandler
                        }
                        val ssid = call.argument<String>("ssid")
                        val password = call.argument<String>("password")
                        if (ssid.isNullOrEmpty()) {
                            result.error("INVALID_ARGUMENTS", "ssid is required", null)
                            return@setMethodCallHandler
                        }

                        // Already on this access point: reuse it. Re-requesting the same SSID races the
                        // WiFi stack's teardown, and the OS then swallows the connect dialog.
                        // Capabilities prove the network is still up; a torn-down one has none.
                        val live = moduleNetwork
                        if (live != null && moduleSsid == ssid &&
                            connectivityManager.getNetworkCapabilities(live) != null) {
                            Log.d("MainActivity", "WiFi direct: already on $ssid, reusing the network")
                            finishWifiConnect(false)
                            result.success(true)
                            return@setMethodCallHandler
                        }

                        // setSsid / setWpa2Passphrase throw on invalid input (passphrase outside 8..63
                        // ASCII characters, SSID over 32 bytes). Uncaught, the Dart side gets no reply.
                        val specifierBuilder = WifiNetworkSpecifier.Builder()
                        try {
                            specifierBuilder.setSsid(ssid)
                            if (!password.isNullOrEmpty()) {
                                specifierBuilder.setWpa2Passphrase(password)
                            }
                        } catch (e: Exception) {
                            Log.e("MainActivity", "WiFi direct: invalid credentials for $ssid", e)
                            result.error("INVALID_CREDENTIALS", e.message ?: "Invalid SSID or passphrase", null)
                            return@setMethodCallHandler
                        }
                        // NET_CAPABILITY_INTERNET is a DEFAULT of NetworkRequest.Builder and must be
                        // removed: the module AP has no internet, so onAvailable would never fire although
                        // the phone associates and the system UI says "connected".
                        val request = NetworkRequest.Builder()
                            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                            .setNetworkSpecifier(specifierBuilder.build())
                            .build()

                        // Drop a previous module connection first and answer its Dart future. The new
                        // serial makes all its callbacks no-ops.
                        val hadPreviousRequest = wifiConnectCallback != null
                        val hadConnectedNetwork = moduleNetwork != null
                        val attempt = ++wifiAttempt
                        finishWifiConnect(false)
                        releaseWifiRequest()
                        stopRelay()
                        if (hadConnectedNetwork) {
                            connectivityManager.bindProcessToNetwork(null)
                        }
                        moduleNetwork = null
                        moduleSsid = null

                        val callback = object : ConnectivityManager.NetworkCallback() {
                            override fun onAvailable(network: Network) {
                                mainHandler.post {
                                    if (attempt != wifiAttempt) {
                                        Log.d("MainActivity", "WiFi direct: $ssid available under a superseded attempt, ignored")
                                        return@post
                                    }
                                    moduleNetwork = network
                                    moduleSsid = ssid
                                    // NOT releaseWifiRequest(): unregistering the callback drops the network.
                                    cancelWifiWatchdog()
                                    Log.d("MainActivity", "WiFi direct: connected to $ssid (app-scoped, default network untouched)")
                                    finishWifiConnect(true)
                                }
                            }

                            override fun onUnavailable() {
                                Log.d("MainActivity", "WiFi direct: $ssid unavailable")
                                mainHandler.post {
                                    if (attempt != wifiAttempt) return@post
                                    // A specifier request left registered after its timeout blocks the
                                    // OS dialog of the next one.
                                    releaseWifiRequest()
                                    finishWifiConnect(false)
                                }
                            }

                            override fun onLost(network: Network) {
                                mainHandler.post {
                                    // A later attempt owns the relay and the process binding now.
                                    if (attempt != wifiAttempt) return@post
                                    val current = moduleNetwork
                                    if (current != null && current != network) return@post
                                    Log.d("MainActivity", "WiFi direct: connection to $ssid lost")
                                    moduleNetwork = null
                                    moduleSsid = null
                                    connectivityManager.bindProcessToNetwork(null)
                                    stopRelay()
                                    finishWifiConnect(false)
                                }
                            }
                        }
                        wifiConnectCallback = callback
                        wifiConnectResult = result

                        val issueRequest = Runnable {
                            if (attempt != wifiAttempt) return@Runnable
                            try {
                                connectivityManager.requestNetwork(request, callback, WIFI_REQUEST_TIMEOUT_MS)
                                // requestNetwork's timeout is no promise: an abandoned dialog or an OEM
                                // that drops the request leaves every callback unfired, and the registered
                                // request blocks the next attempt's dialog.
                                val watchdog = Runnable {
                                    if (attempt != wifiAttempt) return@Runnable
                                    Log.w("MainActivity", "WiFi direct: no answer for $ssid, releasing the request")
                                    releaseWifiRequest()
                                    moduleNetwork = null
                                    moduleSsid = null
                                    finishWifiConnect(false)
                                }
                                wifiWatchdog = watchdog
                                mainHandler.postDelayed(watchdog, WIFI_REQUEST_TIMEOUT_MS + 5_000L)
                            } catch (e: Exception) {
                                Log.e("MainActivity", "WiFi direct: requestNetwork failed", e)
                                wifiConnectCallback = null
                                val pending = wifiConnectResult
                                wifiConnectResult = null
                                try {
                                    pending?.error("REQUEST_FAILED", e.message ?: e.toString(), null)
                                } catch (_: Exception) {}
                            }
                        }
                        // Re-requesting right after unregistering races the WiFi stack's teardown, and
                        // the OS silently swallows the connect dialog. Wait, longer if a network was up:
                        // the supplicant must leave the AP and rejoin the phone's own network first.
                        if (hadPreviousRequest || hadConnectedNetwork) {
                            mainHandler.postDelayed(
                                issueRequest, if (hadConnectedNetwork) 1_500 else 600)
                        } else {
                            issueRequest.run()
                        }
                    }
                    "ensureLocalNetworkAccess" -> {
                        // Android 17 (API 37) requires this runtime permission for ALL traffic to local
                        // addresses and drops packets without it, which looks like a dead module. Ask
                        // before the direct-connect flow starts.
                        if (Build.VERSION.SDK_INT < 37) {
                            result.success(true)
                        } else if (checkSelfPermission(LOCAL_NETWORK_PERMISSION) ==
                            PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(true)
                        } else if (localNetworkPermissionResult != null) {
                            // A dialog is already up; a second request would strand the first reply.
                            result.error("PENDING", "A permission request is already in progress", null)
                        } else {
                            localNetworkPermissionResult = result
                            requestPermissions(
                                arrayOf(LOCAL_NETWORK_PERMISSION),
                                LOCAL_NETWORK_PERMISSION_REQUEST
                            )
                        }
                    }
                    "startRelay" -> {
                        val network = moduleNetwork
                        val targetHost = call.argument<String>("targetHost")
                        val targetPort = call.argument<Int>("targetPort") ?: 80
                        // Capabilities prove the network is still up. A relay over a torn-down one accepts
                        // loopback connections and delivers nothing; an error lets the caller rejoin.
                        if (network == null || targetHost.isNullOrEmpty() ||
                            connectivityManager.getNetworkCapabilities(network) == null) {
                            result.error("NO_NETWORK", "Module WiFi network not connected", null)
                            return@setMethodCallHandler
                        }
                        try {
                            lastRelayError = null
                            result.success(startRelay(network, targetHost, targetPort))
                        } catch (e: Exception) {
                            Log.e("MainActivity", "WiFi relay start failed", e)
                            result.error("RELAY_FAILED", e.message, null)
                        }
                    }
                    "relayStatus" -> {
                        // Diagnostics for a failed direct connection. The AP link has no address for the
                        // first second or two after the join, while the module runs DHCP.
                        val network = moduleNetwork
                        val link = network?.let { connectivityManager.getLinkProperties(it) }
                        result.success(mapOf(
                            "lastError" to lastRelayError,
                            "addresses" to (link?.linkAddresses?.joinToString(", ") ?: ""),
                            "interface" to (link?.interfaceName ?: ""),
                            "hasNetwork" to (network != null),
                            // A softAP that gives an address but no matching route leaves the module
                            // unreachable, relay or not.
                            "routes" to (link?.routes?.joinToString(", ") ?: ""),
                            "relayListening" to (relayServer?.isClosed == false),
                        ))
                    }
                    "bindProcess" -> {
                        // Fallback if the relay cannot be used: routes the whole app through the AP.
                        val network = moduleNetwork
                        if (network == null) {
                            result.success(false)
                        } else {
                            result.success(connectivityManager.bindProcessToNetwork(network))
                        }
                    }
                    "disconnectWifi" -> {
                        // The serial first: unregistering fires onLost, which must not run into this.
                        wifiAttempt++
                        stopRelay()
                        finishWifiConnect(false)
                        releaseWifiRequest()
                        moduleNetwork = null
                        moduleSsid = null
                        connectivityManager.bindProcessToNetwork(null)
                        Log.d("MainActivity", "WiFi direct: disconnected, relay stopped")
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        Log.d("MainActivity", "Method channels configured")
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        UnifiedPushEngines.activityEngineDetached(flutterEngine)
        releaseNativeConnections()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Releases everything this activity holds outside itself, with its engine. The process outlives
     *  the activity (headless push engine, widget worker), so a leftover `bindProcess` would route
     *  all its sockets over an access point with no internet. Also on a configuration change: the
     *  engine goes with the activity, and the next instance cannot reach these fields. Pending Dart
     *  replies are answered best effort. */
    private fun releaseNativeConnections() {
        networkCallback?.let {
            try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {}
        }
        networkCallback = null
        networkEventSink = null
        synchronized(availableNetworks) { availableNetworks.clear() }

        // The serial first: unregistering fires onLost.
        wifiAttempt++
        finishWifiConnect(false)
        releaseWifiRequest()
        stopRelay()
        moduleNetwork = null
        moduleSsid = null
        try { connectivity.bindProcessToNetwork(null) } catch (_: Exception) {}

        localNetworkPermissionResult?.let {
            localNetworkPermissionResult = null
            try { it.success(false) } catch (_: Exception) {}
        }

        // A link arriving now waits for the next engine.
        methodChannel = null
        shortcutsChannel = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A fresh start only: a recreated activity, or one relaunched from recents, carries its
        // original, already handled intent.
        val fromHistory = ((intent?.flags ?: 0) and
            Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        if (savedInstanceState == null && !fromHistory) handleIntent(intent, fromCreate = true)
        // Shortcuts pinned by an older version restart the app on a tap, or name no component, so any
        // app claiming the scheme could take them.
        if (savedInstanceState == null) refreshPinnedShortcutIntents()
    }

    // On-screen state for the native badge reset, which leaves the shade alone then
    // (OvmsUnifiedPushService.kt).
    override fun onStart() {
        super.onStart()
        UnifiedPushEngines.activityStarted()
    }

    override fun onStop() {
        UnifiedPushEngines.activityStopped()
        super.onStop()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != LOCAL_NETWORK_PERMISSION_REQUEST) return
        val pending = localNetworkPermissionResult ?: return
        localNetworkPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        Log.d("MainActivity", "Local network access granted: $granted")
        try { pending.success(granted) } catch (_: Exception) {}
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent, fromCreate = false)
    }

    /** [fromCreate]: the link that started this activity. [methodChannel] is already set then, but the
     *  Dart entrypoint starts only in `onStart` and the engine drops earlier messages, so the link
     *  waits in [pendingUri] for Dart's `getInitialUri`. Only a link reaching a running activity
     *  ([onNewIntent]) is pushed. */
    private fun handleIntent(intent: Intent?, fromCreate: Boolean) {
        if (intent == null) return

        val action = intent.action
        val data = intent.data

        Log.d("MainActivity", "handleIntent - action: $action, data: ${redactLink(data?.toString())}")

        if (action == Intent.ACTION_VIEW && data != null) {
            val uriString = data.toString()
            Log.d("MainActivity", "Deep link received: ${redactLink(uriString)}")

            val channel = methodChannel
            if (!fromCreate && channel != null) {
                channel.invokeMethod("onDeepLink", uriString)
            } else {
                pendingUri = uriString
                Log.d("MainActivity", "Storing URI for getInitialUri: ${redactLink(uriString)}")
            }
        }
    }

    /** Masks the vehicle PIN, the shortcut token or signature, and the raw `command` (by length: it can
     *  carry a secret such as `config set modem pincode 1234`). Logcat is readable by adb and crash
     *  collectors, and Log.d is not stripped from a release build. */
    private fun redactLink(uri: String?): String? =
        uri?.replace(Regex("([?&](pin|token|sig)=)[^&#]*"), "$1***")
            ?.replace(Regex("([?&]command=)([^&#]*)")) { m ->
                "${m.groupValues[1]}<${m.groupValues[2].length} chars>"
            }

    /** Waits for preference writes that a plain process exit would lose.
     *
     *  flutter_secure_storage writes with `apply()`, which QueuedWork defers ~100 ms and Runtime.exit
     *  never flushes; the factory reset deletes the API key from that file just before exiting. A
     *  `commit()` on the same file is documented to block until its outstanding `apply()`s are done.
     *  The SharedPreferences plugin and home_widget commit synchronously. The file name is the
     *  plugin's default, which SecureCredentialStore keeps. */
    private fun flushPendingPreferenceWrites() {
        try {
            getSharedPreferences("FlutterSecureStorage", MODE_PRIVATE).edit().commit()
        } catch (e: Exception) {
            Log.w("MainActivity", "Preference flush before exit failed: ${e.message}")
        }
    }
}
