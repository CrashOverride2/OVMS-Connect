package com.CrashOverride.OVMS

import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import org.json.JSONException
import org.json.JSONObject
import org.unifiedpush.android.connector.FailedReason
import org.unifiedpush.android.connector.data.PushEndpoint
import org.unifiedpush.android.connector.data.PushMessage
import org.unifiedpush.flutter.connector.Call
import org.unifiedpush.flutter.connector.PLUGIN_ARG_ENDPOINT_KEY_AUTH
import org.unifiedpush.flutter.connector.PLUGIN_ARG_ENDPOINT_KEY_PUBKEY
import org.unifiedpush.flutter.connector.PLUGIN_ARG_ENDPOINT_TEMP
import org.unifiedpush.flutter.connector.PLUGIN_ARG_ENDPOINT_URL
import org.unifiedpush.flutter.connector.PLUGIN_ARG_INSTANCE
import org.unifiedpush.flutter.connector.PLUGIN_ARG_MESSAGE_CONTENT
import org.unifiedpush.flutter.connector.PLUGIN_ARG_MESSAGE_DECRYPTED
import org.unifiedpush.flutter.connector.PLUGIN_ARG_REASON
import org.unifiedpush.flutter.connector.PLUGIN_CALL_MESSAGE
import org.unifiedpush.flutter.connector.PLUGIN_CALL_NEW_ENDPOINT
import org.unifiedpush.flutter.connector.PLUGIN_CALL_REGISTRATION_FAILED
import org.unifiedpush.flutter.connector.PLUGIN_CALL_TEMP_UNAVAILABLE
import org.unifiedpush.flutter.connector.PLUGIN_CALL_UNREGISTERED
import org.unifiedpush.flutter.connector.Plugin
import org.unifiedpush.flutter.connector.UnifiedPushService

/**
 * Replaces the plugin's push service, which starts its headless engine (`main` with
 * `--unifiedpush-bg`) only in `onCreate` and only while `Plugin.count == 0`. The count is never
 * decremented, and a collecting engine stops when a newer plugin initialises (`takeWhile` on a
 * newer `PLUGIN_CALL_OWN`) or its engine detaches. So once an activity had run, a push reached
 * `Plugin.calls` with nobody collecting and showed only at the next app start.
 *
 * This asks `calls.subscriptionCount` on every event and starts an engine when nothing listens.
 * Order matters: each decision, with its replay-buffer reset and engine start, runs on the main
 * thread before that event's emit is queued, and emits and resets share one serial emitter
 * ([UnifiedPushEngines.emitCall]). Otherwise a reset wipes the push it starts an engine for.
 *
 * Nothing here may touch the service itself, only `applicationContext` and [UnifiedPushEngines]:
 * the connector unbinds five seconds after the last event (3.3.6+; up to 3.3.5 after the first)
 * and may destroy an instance while its events are handled. Events arrive on the receiver's
 * executor thread, not the main one.
 *
 * The server's silent badge reset (`{"type": "badge_reset"}`, sent when another device of the
 * account opens the app) is answered natively ([PushNotifications.cancelShown]) and never starts
 * an engine. It also goes to the Dart side while an earlier push may still be on its way to the
 * shade ([UnifiedPushEngines.deliveryInFlight]), which then cancels after showing that push.
 */
class OvmsUnifiedPushService : UnifiedPushService() {

    private val mainHandler = Handler(Looper.getMainLooper())

    // With `Plugin.count == 0` the base would start an engine before the event is known, even for a
    // badge reset. An unattached plugin only raises the count (no collector, no `OWN`), so the base
    // starts nothing and [beforeEmit] decides with the event in hand.
    override fun onCreate() {
        if (Plugin.count == 0) Plugin()
        super.onCreate()
    }

    // The application context: the connector may destroy this instance while its events are handled.
    override fun getEngine(context: Context): FlutterEngine =
        UnifiedPushEngines.replaceHeadless(context) { startEngine(context.applicationContext) }

    private fun startEngine(context: Context): FlutterEngine = super.getEngine(context)

    /**
     * Runs [block] on the main thread, in arrival order. A posted block is covered by a short wake
     * lock taken here, on the receiver's thread: the connector releases its own when this callback
     * returns, before [block] can decide on a longer one. Released once every posted block has run.
     */
    private fun onMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            UnifiedPushEngines.holdForHandover(applicationContext)
            mainHandler.post {
                try {
                    block()
                } finally {
                    UnifiedPushEngines.handoverDone()
                }
            }
        }
    }

    /**
     * Decides whether [call] needs an engine, then emits it. [UnifiedPushEngines] also re-emits
     * [call] if it has to go back into an emptied replay buffer.
     */
    private fun dispatch(startsCollector: Boolean, call: Call) {
        val app = applicationContext
        UnifiedPushEngines.beforeEmit(app, startsCollector, { getEngine(app) }, call)
    }

    override fun onMessage(message: PushMessage, instance: String) {
        val badgeReset = PushNotifications.isBadgeReset(message.content)
        onMain {
            if (badgeReset) {
                // Not while the app is on screen: it cleared the shade when it came forward and the
                // user saw what arrived since. The FCM `onMessage` ignores the reset likewise.
                if (UnifiedPushEngines.appVisible) return@onMain
                PushNotifications.cancelShown(applicationContext)
                // An earlier push may not be in the shade yet: the Dart side cancels once it is.
                // Not counted, so it starts no engine and is never waited for.
                if (UnifiedPushEngines.deliveryInFlight()) {
                    dispatch(startsCollector = false, messageCall(message, instance))
                }
            } else {
                dispatch(startsCollector = true, messageCall(message, instance))
            }
        }
    }

    // The Dart side registers the new endpoint with the server.
    override fun onNewEndpoint(endpoint: PushEndpoint, instance: String) {
        val call = Call(PLUGIN_CALL_NEW_ENDPOINT, mapOf(
            PLUGIN_ARG_INSTANCE to instance,
            PLUGIN_ARG_ENDPOINT_URL to endpoint.url,
            PLUGIN_ARG_ENDPOINT_KEY_PUBKEY to endpoint.pubKeySet?.pubKey,
            PLUGIN_ARG_ENDPOINT_KEY_AUTH to endpoint.pubKeySet?.auth,
            PLUGIN_ARG_ENDPOINT_TEMP to endpoint.temporary,
        ))
        onMain { dispatch(startsCollector = true, call) }
    }

    // The Dart side records the failed state the settings screen shows.
    override fun onRegistrationFailed(reason: FailedReason, instance: String) {
        val call = Call(PLUGIN_CALL_REGISTRATION_FAILED, mapOf(
            PLUGIN_ARG_INSTANCE to instance,
            PLUGIN_ARG_REASON to reason.name,
        ))
        onMain { dispatch(startsCollector = true, call) }
    }

    // The Dart side only logs these two: not worth an engine of their own.
    override fun onUnregistered(instance: String) {
        val call = Call(PLUGIN_CALL_UNREGISTERED, mapOf(PLUGIN_ARG_INSTANCE to instance))
        onMain { dispatch(startsCollector = false, call) }
    }

    override fun onTempUnavailable(instance: String) {
        val call = Call(PLUGIN_CALL_TEMP_UNAVAILABLE, mapOf(PLUGIN_ARG_INSTANCE to instance))
        onMain { dispatch(startsCollector = false, call) }
    }

    /**
     * Built exactly as the plugin's service builds it (method names, keys), as are the other events,
     * but emitted through [UnifiedPushEngines.emitCall]. The plugin's `super` calls launch one
     * coroutine each on `Dispatchers.IO`, which can swap two pushes or land an emit after a reset.
     */
    private fun messageCall(message: PushMessage, instance: String) =
        Call(PLUGIN_CALL_MESSAGE, mapOf(
            PLUGIN_ARG_INSTANCE to instance,
            PLUGIN_ARG_MESSAGE_CONTENT to message.content,
            PLUGIN_ARG_MESSAGE_DECRYPTED to message.decrypted,
        ))
}

/**
 * The vehicle pushes in the shade. Must follow the same rule as
 * `NotificationService.cancelShownPushNotifications` on the Dart side.
 */
internal object PushNotifications {
    private const val TAG = "PushNotifications"

    /** `_androidChannel` in notification_service.dart, and FCM's default. */
    private const val CHANNEL_ID = "high_importance_channel"

    /** Whether a UnifiedPush payload is the server's silent badge reset. */
    fun isBadgeReset(content: ByteArray): Boolean = try {
        JSONObject(String(content, Charsets.UTF_8)).optString("type") == "badge_reset"
    } catch (e: JSONException) {
        false
    }

    /**
     * Cancels the notifications in [CHANNEL_ID] (the launcher's dot and count) and leaves the rest,
     * such as a shortcut's result. Below Android 8 there are no channels, so all go.
     */
    fun cancelShown(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        try {
            for (shown in manager.activeNotifications) {
                val channel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    shown.notification.channelId
                } else {
                    null
                }
                if (channel != null && channel != CHANNEL_ID) continue
                manager.cancel(shown.tag, shown.id)
            }
            Log.d(TAG, "Badge reset: shown pushes cancelled")
        } catch (e: RuntimeException) {
            Log.e(TAG, "Badge reset failed", e)
        }
    }
}

/**
 * Process-wide bookkeeping for the push engines, shared by [OvmsUnifiedPushService] and
 * [MainActivity]. Runs on the main thread except the delivery watch and the handover wake lock;
 * delivery counts and the subscription checks they depend on are taken under [lock].
 *
 * Plugin rule: of the plugins whose Dart side has initialised, the one with the highest id
 * collects, as a collector stops at a newer plugin's `OWN` (replayed or live). Ids follow engine
 * creation, so every engine, the headless one included, gets a number from [nextSeq].
 *
 * Bounds on "start an engine when nobody listens":
 *
 *  - **Not while an activity engine is about to collect.** Its plugin exists from
 *    `configureFlutterEngine` on, but its Dart side subscribes only after the first frame, then
 *    announces itself (`unifiedPushReady` → [activityCollects]); events wait in the replay buffer.
 *    A headless engine started then would be newer and take every later push from the app. An
 *    activity that never announces counts for [ANNOUNCE_GRACE_MS] only ([activityWillCollect]),
 *    then its events get an engine ([startForStrandedEvents]).
 *  - **One headless engine.** The previous one is destroyed before the next starts, also
 *    [HEADLESS_LINGER_MS] after a newer activity took over ([activityCollects]), and
 *    [HEADLESS_IDLE_MS] after its last event once nothing is undelivered. It stays beside an older
 *    activity, which never collects while it lives.
 *  - **A starting engine counts as listening** for [STARTUP_GRACE_MS], as its Dart side subscribes
 *    late, unless a newer activity engine is attached or has announced.
 *  - **Replay only what was not delivered.** `Plugin.calls` replays its last twenty events to a
 *    plugin that finds no other subscriber, and the Dart side cannot tell old pushes apart (no id).
 *    An event emitted while nobody listens is therefore counted and kept until the first
 *    subscriber, which replays the buffer. Before an engine starts or attaches with nobody
 *    listening, the buffer is emptied and only undelivered events are emitted again
 *    ([replayOnlyUndelivered]). A missed subscription errs towards repeating an event.
 *  - **An event handed to a subscriber that leaves is counted after all.** The emit runs after the
 *    decision, on `Dispatchers.IO`, so the collector may be gone by then. The event is rechecked
 *    after [EMIT_SETTLE_MS]; a buffer reset before that counts and re-emits it at once.
 *  - **Nothing counted is left stranded.** When the last engine that would have collected goes away
 *    with events undelivered, a headless engine starts then, not at the next push.
 *
 * Wake locks are time-bounded and released early: the handover lock when every posted decision has
 * run, the delivery lock (taken for every event worth an engine) [DELIVERY_SETTLE_MS] after a
 * subscriber has every message. A non-message event, such as an endpoint registered over the
 * network, keeps the full [DELIVERY_WAKELOCK_MS].
 */
internal object UnifiedPushEngines {
    private const val TAG = "UnifiedPushEngines"
    private const val STARTUP_GRACE_MS = 15_000L
    private const val HEADLESS_LINGER_MS = 30_000L
    private const val DELIVERY_WAKELOCK_MS = 20_000L
    private const val HANDOVER_WAKELOCK_MS = 3_000L
    /** Long enough for a destroyed engine's collector to have unsubscribed. */
    private const val DETACH_SETTLE_MS = 1_000L
    /**
     * How long an attached activity engine that has not announced counts as about to collect. Its
     * Dart side initialises UnifiedPush after the first frame: seconds on a slow cold start.
     */
    private const val ANNOUNCE_GRACE_MS = 30_000L
    /**
     * How long an announcement stands in for a subscription: the plugin subscribes in a coroutine on
     * `Dispatchers.IO`, a moment after answering `initialized`.
     */
    private const val SUBSCRIBE_SETTLE_MS = 2_000L
    /** Long enough for the plugin's emit on `Dispatchers.IO` to have run. */
    private const val EMIT_SETTLE_MS = 1_000L
    /** `Plugin.calls`' replay size; older undelivered events are gone anyway. */
    private const val REPLAY_SIZE = 20
    /** How long the delivery wake lock outlasts the handover: the Dart side still has to show it. */
    private const val DELIVERY_SETTLE_MS = 5_000L
    /** How long a headless engine handed nothing more is kept for the next push. */
    private const val HEADLESS_IDLE_MS = 10 * 60_000L

    /**
     * The only path into `Plugin.calls`, serial on `Dispatchers.IO`. A channel, not
     * `limitedParallelism(1)`: an emit can suspend (full buffer) and the next must still wait.
     * Buffer resets go through it too ([replayOnlyUndelivered]).
     */
    private val emitQueue = Channel<suspend () -> Unit>(Channel.UNLIMITED)

    private val mainHandler = Handler(Looper.getMainLooper())

    private var headlessEngine: FlutterEngine? = null
    private var headlessStartedAt = 0L
    /** [headlessEngine]'s place in the creation order. */
    private var headlessSeq = -1L
    private var wakeLock: PowerManager.WakeLock? = null
    private var handoverLock: PowerManager.WakeLock? = null
    /** Posted decisions not run yet; the handover lock is held while above zero. */
    private var pendingHandovers = 0
    /** When the headless engine was last handed an event. */
    private var lastEventAt = 0L
    private val idleCheck = Runnable { destroyIdleHeadless() }
    private val deliveryRelease = Runnable {
        if (now() < keepDeliveryLockUntil) return@Runnable
        if (!undelivered() && someoneSubscribed()) wakeLock?.takeIf { it.isHeld }?.release()
    }
    /**
     * The delivery lock must not be released early before this time: a non-message event (new
     * endpoint, failed registration) may still do network work in Dart. Main thread only.
     */
    private var keepDeliveryLockUntil = 0L
    /** How to start a headless engine; set by the service with every event. */
    private var starter: (() -> FlutterEngine)? = null
    private var starterContext: Context? = null

    private class ActivityEngine(val seq: Long, val attachedAt: Long)

    /** Attached activity engines. */
    private val activityEngines = HashMap<FlutterEngine, ActivityEngine>()
    /** One counter for every engine, headless ones included (= plugin order). */
    private var nextSeq = 0L
    /** The newest activity engine that has announced, while attached. */
    private var collectingActivity: FlutterEngine? = null
    private var collectingAnnouncedAt = 0L
    private var newestAnnouncedSeq = -1L

    /** `MainActivity` instances between `onStart` and `onStop`. */
    private var visibleActivities = 0

    /** Whether a `MainActivity` is on screen. */
    val appVisible: Boolean
        get() = visibleActivities > 0

    private val lock = Any()
    /** Events emitted while nobody collected (under [lock]). */
    private var orphanedEvents = 0L
    /** [orphanedEvents] as it stood when a subscriber was last seen. */
    private var deliveredEvents = 0L
    /**
     * Counted events nobody has received yet, oldest first (under [lock]);
     * [replayOnlyUndelivered] puts them back into an emptied buffer.
     */
    private val undeliveredCalls = ArrayDeque<Call>()

    /** An event that found a subscriber, until [recheckHandedOver] has looked. */
    private class Handover(val call: Call) {
        var settled = false
    }

    /** Handovers within [EMIT_SETTLE_MS] (main thread). */
    private val handovers = ArrayList<Handover>()

    init {
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            for (action in emitQueue) {
                try {
                    action()
                } catch (e: Exception) {
                    Log.e(TAG, "Push event emit failed", e)
                }
            }
        }
        // A subscriber seen after an event was emitted with nobody listening has received it: it
        // found no other subscriber, so it replayed the buffer. The count is read again under the
        // lock, so a stale value cannot mark a newly counted event delivered.
        CoroutineScope(SupervisorJob() + Dispatchers.Default).launch {
            Plugin.calls.subscriptionCount.collect {
                val messagesOnly = synchronized(lock) {
                    if (!someoneSubscribed() || orphanedEvents == deliveredEvents) {
                        return@synchronized null
                    }
                    val onlyMessages = undeliveredCalls.all { it.method == PLUGIN_CALL_MESSAGE }
                    deliveredEvents = orphanedEvents
                    undeliveredCalls.clear()
                    onlyMessages
                }
                // A message only has to be shown, so the lock may end early; anything else may be
                // network work in Dart (registering an endpoint) and keeps it.
                if (messagesOnly == true) {
                    mainHandler.post {
                        mainHandler.removeCallbacks(deliveryRelease)
                        mainHandler.postDelayed(deliveryRelease, DELIVERY_SETTLE_MS)
                    }
                }
            }
        }
    }

    /** Emits [call] into `Plugin.calls`, after everything queued before it. */
    fun emitCall(call: Call) {
        emitQueue.trySend { Plugin.calls.emit(call) }
    }

    /** Counts [call] as emitted with nobody listening. Under [lock]. */
    private fun countUndelivered(call: Call) {
        orphanedEvents++
        undeliveredCalls.addLast(call)
        while (undeliveredCalls.size > REPLAY_SIZE) undeliveredCalls.removeFirst()
    }

    private fun now(): Long = SystemClock.elapsedRealtime()

    private fun someoneSubscribed(): Boolean =
        Plugin.calls.subscriptionCount.value > 0

    private fun undelivered(): Boolean =
        synchronized(lock) { orphanedEvents != deliveredEvents }

    private fun headlessStarting(): Boolean {
        if (headlessEngine == null || now() - headlessStartedAt >= STARTUP_GRACE_MS) return false
        // A newer activity engine supersedes it once announced, or while attached. One that went
        // away unannounced does not.
        return newestAnnouncedSeq < headlessSeq &&
            activityEngines.values.none { it.seq > headlessSeq }
    }

    /**
     * Whether an activity engine's subscription may still be on its way. Asked only while nobody is
     * subscribed. That is:
     *
     *  - one newer than every announced one and attached less than [ANNOUNCE_GRACE_MS] ago;
     *  - the newest announced one, for [SUBSCRIBE_SETTLE_MS] after the announcement.
     *
     * Past those, nobody subscribed means nobody collects.
     */
    private fun activityWillCollect(): Boolean {
        val t = now()
        if (collectingActivity != null && t - collectingAnnouncedAt < SUBSCRIBE_SETTLE_MS) return true
        return activityEngines.values.any {
            it.seq > newestAnnouncedSeq && t - it.attachedAt < ANNOUNCE_GRACE_MS
        }
    }

    /**
     * Whether an earlier event may still be on its way to a Dart side. The badge reset is then handed
     * over behind it instead of only being answered natively.
     */
    fun deliveryInFlight(): Boolean =
        someoneSubscribed() || headlessStarting() || activityWillCollect() ||
            undelivered() || handovers.isNotEmpty()

    /**
     * Called on the main thread with every event. Starts a headless engine through [start] when
     * nothing will collect the event and [startsCollector] says it is worth one, then emits [call],
     * after any buffer reset so the reset cannot take it.
     */
    fun beforeEmit(
        context: Context,
        startsCollector: Boolean,
        start: () -> FlutterEngine,
        call: Call,
    ) {
        starter = start
        starterContext = context
        if (headlessEngine != null) {
            lastEventAt = now()
            scheduleIdleCheck(HEADLESS_IDLE_MS)
        }
        if (someoneSubscribed()) {
            // Log-only events are not counted, so they need no recheck.
            if (startsCollector) {
                val handover = Handover(call)
                handovers.add(handover)
                mainHandler.postDelayed({ recheckHandedOver(handover) }, EMIT_SETTLE_MS)
                // The connector's lock and the handover lock both end before the queued emit
                // reaches the Dart side.
                holdForDelivery(context)
                if (call.method != PLUGIN_CALL_MESSAGE) {
                    // An earlier message's early release must not cut this one's work short.
                    keepDeliveryLockUntil = now() + DELIVERY_WAKELOCK_MS
                } else {
                    // A message only has to be shown: released early.
                    mainHandler.postDelayed(deliveryRelease, DELIVERY_SETTLE_MS)
                }
            }
            emitCall(call)
            return
        }
        // Log-only in Dart, or the badge reset: not counted, so a reset may take it.
        if (!startsCollector) {
            emitCall(call)
            return
        }
        val activity = activityWillCollect()
        if (!activity && !headlessStarting()) {
            Log.d(TAG, "No engine collects push events, starting one")
            replayOnlyUndelivered()
            startHeadless(start)
        }
        synchronized(lock) { if (!someoneSubscribed()) countUndelivered(call) }
        if (!activity) holdForDelivery(context)
        emitCall(call)
    }

    /**
     * Runs [EMIT_SETTLE_MS] after an event found a subscriber. If nobody subscribes now, the
     * collector may have left before the emit, so the event is counted and gets an engine if nothing
     * else will collect it; at worst it is repeated. Already settled if a buffer reset counted it.
     */
    private fun recheckHandedOver(handover: Handover) {
        handovers.remove(handover)
        if (handover.settled) return
        handover.settled = true
        synchronized(lock) {
            if (someoneSubscribed()) return
            countUndelivered(handover.call)
        }
        startForStrandedEvents("A push event may have missed its collector, starting an engine")
    }

    /** Starts a headless engine for counted events nobody received, unless one is about to collect. */
    private fun startForStrandedEvents(reason: String) {
        if (activityWillCollect() || headlessStarting() || someoneSubscribed()) return
        if (!undelivered()) return
        val start = starter ?: return
        Log.d(TAG, reason)
        replayOnlyUndelivered()
        starterContext?.let { holdForDelivery(it) }
        startHeadless(start)
    }

    /**
     * Starts an engine, or logs why not: a throw in this posted runnable would kill the process and
     * the event's emit; the event stays counted for the next engine. Throwable, not Exception: an
     * engine that cannot load its native library fails with an Error.
     */
    private fun startHeadless(start: () -> FlutterEngine) {
        try {
            start()
        } catch (e: Throwable) {
            Log.e(TAG, "Could not start a headless engine", e)
        }
    }

    /** Destroys the previous headless engine and records [create]'s. */
    fun replaceHeadless(context: Context, create: () -> FlutterEngine): FlutterEngine {
        val stale = headlessEngine
        headlessEngine = null
        if (stale != null) {
            Log.d(TAG, "Destroying the previous headless engine")
            stale.destroy()
        }
        holdForDelivery(context)
        // Taken before the engine exists: its plugin is created inside it.
        val seq = nextSeq++
        return create().also {
            headlessEngine = it
            headlessStartedAt = now()
            headlessSeq = seq
            lastEventAt = now()
            scheduleIdleCheck(HEADLESS_IDLE_MS)
        }
    }

    private fun scheduleIdleCheck(delayMs: Long) {
        mainHandler.removeCallbacks(idleCheck)
        mainHandler.postDelayed(idleCheck, delayMs)
    }

    /**
     * Destroys the headless engine once it has been handed nothing for [HEADLESS_IDLE_MS]. Anything
     * undelivered or handed over keeps it, and the check comes back.
     */
    private fun destroyIdleHeadless() {
        val headless = headlessEngine ?: return
        val idleFor = now() - lastEventAt
        if (idleFor < HEADLESS_IDLE_MS) {
            scheduleIdleCheck(HEADLESS_IDLE_MS - idleFor)
            return
        }
        if (undelivered() || handovers.isNotEmpty()) {
            scheduleIdleCheck(HEADLESS_IDLE_MS)
            return
        }
        Log.d(TAG, "The headless engine has been idle, destroying it")
        headlessEngine = null
        headless.destroy()
    }

    /** From [MainActivity.configureFlutterEngine], after the plugins exist. */
    fun activityEngineAttached(engine: FlutterEngine) {
        val attachedAt = now()
        activityEngines[engine] = ActivityEngine(nextSeq++, attachedAt)
        // This engine's plugin replays the buffer if it finds no subscriber.
        replayOnlyUndelivered()
        // If its Dart side never announces, nothing else notices the grace running out.
        mainHandler.postDelayed({
            val entry = activityEngines[engine] ?: return@postDelayed
            if (entry.attachedAt != attachedAt || entry.seq <= newestAnnouncedSeq) return@postDelayed
            startForStrandedEvents("An activity engine never announced, starting an engine for its events")
        }, ANNOUNCE_GRACE_MS + DETACH_SETTLE_MS)
    }

    /**
     * From [MainActivity.cleanUpFlutterEngine]. If no engine is left to collect, undelivered events
     * get a headless engine, delayed because the destroyed engine's collector is only cancelled
     * after this returns.
     */
    fun activityEngineDetached(engine: FlutterEngine) {
        activityEngines.remove(engine)
        if (collectingActivity === engine) collectingActivity = null
        mainHandler.postDelayed({
            // Also when nothing is stranded: the next plugin to subscribe must not replay what this
            // one delivered, even if it attached while this one's collector was still subscribed.
            replayOnlyUndelivered()
            startForStrandedEvents("Undelivered push events and no engine to collect them, starting one")
        }, DETACH_SETTLE_MS)
    }

    /** From `MainActivity.onStart` / `onStop`. */
    fun activityStarted() {
        visibleActivities++
    }

    fun activityStopped() {
        if (visibleActivities > 0) visibleActivities--
    }

    /**
     * [engine]'s Dart side has initialised UnifiedPush. If it is the newest activity engine to do so,
     * its plugin collects from here on, unless a headless engine is newer: this engine's collector
     * then stopped at its `OWN`. An older headless engine has stopped instead; it gets
     * [HEADLESS_LINGER_MS] to finish what it was handed and is then destroyed, unless replaced
     * meanwhile.
     */
    fun activityCollects(engine: FlutterEngine) {
        val seq = activityEngines[engine]?.seq ?: return
        val headless = headlessEngine
        if (headless != null && headlessSeq > seq) {
            // No longer waited for, but not collecting.
            newestAnnouncedSeq = maxOf(newestAnnouncedSeq, seq)
            Log.d(TAG, "An older activity engine announced; the headless engine keeps collecting")
            return
        }
        if (seq > newestAnnouncedSeq) {
            newestAnnouncedSeq = seq
            collectingActivity = engine
            collectingAnnouncedAt = now()
        }
        if (headless == null) return
        mainHandler.postDelayed({
            if (headlessEngine === headless) {
                Log.d(TAG, "An activity collects push events, destroying the headless engine")
                headlessEngine = null
                mainHandler.removeCallbacks(idleCheck)
                headless.destroy()
            }
        }, HEADLESS_LINGER_MS)
    }

    /**
     * Empties the replay buffer while nobody listens and emits the undelivered events into it again,
     * in order and ahead of what the caller emits next. A handover within [EMIT_SETTLE_MS] is counted
     * and re-emitted too: its collector is gone and may not have got the event.
     *
     * Reset and re-emits are one step in [emitQueue]; a reset made directly would let a pending
     * earlier emit land beside its re-emitted copy. If a subscriber has come by the time the step
     * runs, it has replayed the buffer, and the step does nothing.
     */
    @OptIn(ExperimentalCoroutinesApi::class)
    private fun replayOnlyUndelivered() {
        val replay: List<Call>
        synchronized(lock) {
            if (someoneSubscribed()) return
            for (handover in handovers) {
                if (handover.settled) continue
                handover.settled = true
                countUndelivered(handover.call)
            }
            replay = undeliveredCalls.toList()
        }
        emitQueue.trySend {
            val reset = synchronized(lock) {
                if (someoneSubscribed()) false else {
                    Plugin.calls.resetReplayCache()
                    true
                }
            }
            if (reset) {
                if (replay.isNotEmpty()) {
                    Log.d(TAG, "Replay buffer emptied, ${replay.size} undelivered event(s) emitted again")
                }
                replay.forEach { Plugin.calls.emit(it) }
            }
        }
    }

    /**
     * Keeps the CPU up while a headless engine boots and shows the push: the connector releases its
     * wake lock at the handover, long before a cold Dart isolate is ready. Time-bounded.
     */
    private fun holdForDelivery(context: Context) {
        mainHandler.removeCallbacks(deliveryRelease)
        val lock = wakeLock ?: newWakeLock(context, "ovms:unifiedpush-delivery")
            .also { wakeLock = it }
        lock.acquire(DELIVERY_WAKELOCK_MS)
    }

    /**
     * Bridges the connector's wake lock, released when the service callback returns, and the posted
     * decision on the main thread. A lock of its own: re-acquiring [wakeLock] with a shorter timeout
     * would cut a delivery hold short. Called on the receiver's thread; [handoverDone] releases it.
     */
    @Synchronized
    fun holdForHandover(context: Context) {
        val lock = handoverLock ?: newWakeLock(context, "ovms:unifiedpush-handover")
            .also { handoverLock = it }
        pendingHandovers++
        lock.acquire(HANDOVER_WAKELOCK_MS)
    }

    /** A posted decision has run (main thread). */
    @Synchronized
    fun handoverDone() {
        if (pendingHandovers > 0) pendingHandovers--
        if (pendingHandovers == 0) handoverLock?.takeIf { it.isHeld }?.release()
    }

    private fun newWakeLock(context: Context, tag: String): PowerManager.WakeLock =
        (context.applicationContext.getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, tag)
            .apply { setReferenceCounted(false) }
}
