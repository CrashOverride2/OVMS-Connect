import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart'
    show
        apiSegment,
        serverHttpClient,
        storedApiServer,
        storedCertificateExemptHost;
import 'package:ovms_connect/core/services/notification_inbox.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:ovms_connect/core/services/unified_push.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/modem_pin.dart';
import 'package:ovms_connect/core/utils/push_badge.dart';

/// Upper bound on every HTTP call here. Without one, `http` waits on the OS
/// socket timeout, minutes on a stalled link, and the push registration
/// neither succeeds nor fails. Same value as `OvmsApiClient`.
const Duration _httpTimeout = Duration(seconds: 20);

/// Upper bound on asking Firebase for the device's token: without Play
/// services, behind a captive portal or before APNs has answered, `getToken()`
/// and `getAPNSToken()` may never return.
const Duration _tokenTimeout = Duration(seconds: 20);

enum UpRegistrationStatus { unknown, pending, registered, failed }

const String _prefsKeyLastRegisteredToken = 'last_registered_push_token';
const String _prefsKeyLastRegisteredVehicleId = 'last_registered_push_vehicle_id';
const String _prefsKeyLastRegisteredUpEndpoint = 'last_registered_up_endpoint';
const String _prefsKeyLastRegisteredUpVehicleId = 'last_registered_up_vehicle_id';

const AndroidNotificationChannel _androidChannel = AndroidNotificationChannel(
  'high_importance_channel',
  'High Importance Notifications',
  description: 'This channel is used for important notifications from the vehicle.',
  importance: Importance.max,
  // Allows the launcher dot and count. The default, spelled out because a
  // channel's badge setting is fixed once created.
  showBadge: true,
);

/// The Android details of every push this app shows itself. [number] is the
/// push's badge count ([pushBadgeNumber]); null leaves it to the launcher.
AndroidNotificationDetails _androidPushDetails({int? number}) =>
    AndroidNotificationDetails(
      _androidChannel.id,
      _androidChannel.name,
      channelDescription: _androidChannel.description,
      icon: '@drawable/ic_notification',
      number: number,
    );

class NotificationService {
  NotificationService({
    @visibleForTesting FlutterLocalNotificationsPlugin? localNotifications,
    @visibleForTesting bool Function()? isIOS,
    @visibleForTesting http.Client Function(String? exemptHost)? httpClient,
  })  : _flutterLocalNotificationsPlugin =
            localNotifications ?? FlutterLocalNotificationsPlugin(),
        _isIOS = isIOS ?? (() => Platform.isIOS),
        _buildHttpClient = httpClient ?? _defaultHttpClient;

  /// Transport for the PyOVMS server, as the REST clients use it: validating,
  /// unless the user exempted [exemptHost] from certificate validation.
  static http.Client _defaultHttpClient(String? exemptHost) =>
      serverHttpClient(exemptHost);

  final http.Client Function(String? exemptHost) _buildHttpClient;

  /// Runs [body] with a client for the stored server, then closes it. The
  /// client honours the server's certificate exemption
  /// ([storedCertificateExemptHost]); plain `http` calls would fail the
  /// handshake on a self-signed server.
  Future<T> _withServerClient<T>(
      Future<T> Function(http.Client client) body) async {
    final prefs = await SharedPreferences.getInstance();
    final client = _buildHttpClient(storedCertificateExemptHost(prefs));
    try {
      return await body(client);
    } finally {
      client.close();
    }
  }

  bool _initialized = false;
  bool get isInitialized => _initialized;

  /// Test seam: what [initializeForAppLifecycle] sets, without Firebase.
  @visibleForTesting
  void debugMarkInitialized() => _initialized = true;

  final bool Function() _isIOS;

  /// The local-notification plugin's initialisation, once started. Shared by
  /// all callers, because an UnifiedPush message replayed at start-up and the
  /// lifecycle setup both ask for it and the launching tap must be dispatched
  /// only once.
  Future<void>? _localNotificationsInit;

  // Resolved on use, not in a field initializer: `FirebaseMessaging.instance`
  // throws without a Firebase app, and the UnifiedPush receiver
  // (`--unifiedpush-bg`) must show a push even if `initializeApp()` failed.
  FirebaseMessaging get _firebaseMessaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin;
  final WidgetService _widgetService = WidgetService();

  String? _activePushServiceName;
  UpRegistrationStatus _upRegistrationStatus = UpRegistrationStatus.unknown;
  UpRegistrationStatus _fcmRegistrationStatus = UpRegistrationStatus.unknown;

  /// Called when a UnifiedPush message arrives, so the provider can add it to
  /// the in-app history.
  void Function(String title, String body, Map<String, dynamic> data)? onUpMessage;

  /// Called when the push service name or UP registration status changes.
  void Function()? onPushStatusChanged;

  /// Called when the user taps a notification this app displayed itself (a
  /// foreground FCM message, a data-only push, a UnifiedPush message). FCM's
  /// own taps arrive through `onMessageOpenedApp`/`getInitialMessage`.
  ///
  /// The argument is the decoded payload, empty when there was none.
  void Function(Map<String, dynamic> data)? get onNotificationTap => _onNotificationTap;
  set onNotificationTap(void Function(Map<String, dynamic> data)? handler) {
    _onNotificationTap = handler;
    final held = _heldTap;
    if (handler != null && held != null) {
      _heldTap = null;
      _postTap(held);
    }
  }

  void Function(Map<String, dynamic> data)? _onNotificationTap;

  /// A tap that came before [onNotificationTap] was set (the one that launched
  /// the app); handed over when the handler is assigned.
  Map<String, dynamic>? _heldTap;

  /// Human-readable name of the active push service (e.g. "ntfy", "Google FCM").
  String get activePushServiceName {
    if (_activePushServiceName != null) return _activePushServiceName!;
    return Platform.isIOS ? 'Firebase FCM' : 'Google FCM';
  }

  UpRegistrationStatus get upRegistrationStatus => _upRegistrationStatus;
  UpRegistrationStatus get fcmRegistrationStatus => _fcmRegistrationStatus;

  FlutterLocalNotificationsPlugin get notificationsPlugin => _flutterLocalNotificationsPlugin;

  static const MethodChannel _badgeChannel = MethodChannel('com.crashoverride.ovms/badge');

  /// `MainActivity`'s lifecycle channel. Told once this engine's UnifiedPush
  /// plugin collects, so a headless push engine still running beside it is
  /// destroyed (`UnifiedPushEngines.activityCollects`).
  static const MethodChannel _lifecycleChannel =
      MethodChannel('com.crashoverride.ovms/lifecycle');

  /// One-time setup that needs no widget context; call from main() before
  /// runApp().
  ///
  /// [headless] is the UnifiedPush receiver's engine (`--unifiedpush-bg`),
  /// which has no activity and therefore none of `MainActivity`'s channels.
  Future<void> initializeForMain({bool headless = false}) async {
    // No-op on iOS.
    try {
      await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_androidChannel);
      appLog('NotificationService: Android channel created.');
    } catch (e) {
      appLog('NotificationService: createNotificationChannel error: $e');
    }

    // Right after the channel the pushes are shown in and before anything
    // slower: in the headless engine a push is waiting for this.
    if (Platform.isAndroid) {
      await _initializeUnifiedPushHandlers(announce: !headless);
    }

    // Not in the headless engine: it draws no widget, and the legacy-key
    // migration needs a channel only `MainActivity` registers.
    if (!headless) {
      try {
        await _widgetService.initialize();
        appLog('NotificationService: Widget service initialized.');
      } catch (e) {
        appLog('NotificationService: Widget service initialization error: $e');
      }
    }

    // Persisted push service name and UP status, for display before the first
    // connection.
    try {
      final prefs = await SharedPreferences.getInstance();
      _activePushServiceName = prefs.getString('active_push_service');
      final statusIndex = prefs.getInt('up_registration_status');
      if (statusIndex != null && statusIndex < UpRegistrationStatus.values.length) {
        _upRegistrationStatus = UpRegistrationStatus.values[statusIndex];
      }
      final fcmStatusIndex = prefs.getInt('fcm_registration_status');
      if (fcmStatusIndex != null && fcmStatusIndex < UpRegistrationStatus.values.length) {
        _fcmRegistrationStatus = UpRegistrationStatus.values[fcmStatusIndex];
      }
    } catch (e) {
      appLog('NotificationService: Error loading persisted push service name: $e');
    }
  }

  /// Sets up the listeners and callbacks of the app's lifecycle. Call from an
  /// early widget like AppInitializer.
  Future<void> initializeForAppLifecycle({
    Function(RemoteMessage message)? onForegroundMessage,
  }) async {
    if (_initialized) return;

    await _ensureLocalNotificationsInitialized();

    // iOS: show alerts in the foreground, but not the badge: the server's
    // count is reset when the app goes to the background, so the icon would
    // keep a badge for something already seen.
    await _firebaseMessaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: false,
      sound: true,
    );

    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      // Keys only: a push carries the module's own text, which can name a
      // wrong SIM PIN in clear.
      appLog('Got a message in foreground: keys=${message.data.keys.toList()}');
      // Another device opened the app. This one is open too and cleared its
      // own badge when it came to the foreground.
      if (isBadgeReset(message.data)) return;
      onForegroundMessage?.call(message);

      final notification = message.notification;
      final hasPlatformPart =
          (notification?.android != null) || (notification?.apple != null);

      final details = NotificationDetails(
        android: _androidPushDetails(number: remoteMessageBadgeNumber(message)),
        iOS: const DarwinNotificationDetails(),
      );

      // Not on iOS: it presents a push with a notification block itself, in the
      // foreground too, and always fills `notification.apple`, so a local copy
      // would be a second banner. Android shows nothing in the foreground.
      if (notification != null && hasPlatformPart && !_isIOS()) {
        await _flutterLocalNotificationsPlugin.show(
          id: notification.hashCode,
          title: notification.title,
          body: notification.body == null
              ? null
              : maskModemPin(notification.body!),
          notificationDetails: details,
          payload: message.data.isEmpty ? null : jsonEncode(message.data),
        );
      } else if (notification == null) {
        // Data-only push: the OS never displays these.
        final content = dataMessageContent(message);
        if (content != null) {
          await _flutterLocalNotificationsPlugin.show(
            id: message.messageId?.hashCode ?? content.body.hashCode,
            title: content.title,
            body: content.body,
            notificationDetails: details,
            payload: jsonEncode(message.data),
          );
        }
      }
    });

    _initialized = true;
    appLog('NotificationService: App lifecycle listeners initialized.');
  }

  /// Whether a push is the server's silent badge reset (`type: badge_reset`),
  /// sent to an account's other devices when one opens the app. It is in FCM's
  /// data, or at the top level of a UnifiedPush message. iOS applies it by
  /// itself (`aps.badge = 0`); on Android the app cancels its notifications,
  /// which are the launcher's dot and count.
  static bool isBadgeReset(Map<String, dynamic> data) =>
      data['type'] == 'badge_reset';

  /// [clearBadge] for the FCM background isolate, which has no service
  /// instance.
  static Future<void> cancelShownNotificationsInBackground() async {
    try {
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await cancelShownPushNotifications(plugin);
      appLog('NotificationService: Badge reset — shown notifications cancelled.');
    } catch (e) {
      appLog('NotificationService: Badge reset failed: $e');
    }
  }

  /// Cancels the vehicle pushes in the Android shade; the launcher's dot and
  /// count are those notifications. Not `cancelAll`, which would also take the
  /// result of a shortcut or automation (`ovms_shortcuts`).
  ///
  /// Pushes are recognised by [_androidChannel], where FCM posts its own too
  /// (`default_notification_channel_id` in the manifest); FCM's carry a tag,
  /// which the cancel needs. Below Android 8 there are no channels and every
  /// notification goes. `PushNotifications.cancelShown`
  /// (`OvmsUnifiedPushService.kt`) must keep the same rule.
  @visibleForTesting
  static Future<void> cancelShownPushNotifications(
      FlutterLocalNotificationsPlugin plugin) async {
    for (final shown in await plugin.getActiveNotifications()) {
      final id = shown.id;
      if (id == null) continue;
      final channel = shown.channelId;
      if (channel != null && channel != _androidChannel.id) continue;
      await plugin.cancel(id: id, tag: shown.tag);
    }
  }

  /// Title and body of a data-only FCM message (PyOVMS sends `title` +
  /// `message`, as for UnifiedPush), or null when it has no displayable text,
  /// e.g. an internal `widget_update`.
  static ({String title, String body})? dataMessageContent(RemoteMessage message) {
    final data = message.data;
    if (data.isEmpty) return null;
    if (data['type'] == 'widget_update' || data.containsKey('widget_update')) {
      return null;
    }
    final body = (data['message'] ?? data['body']) as String?;
    if (body == null || body.isEmpty) return null;
    // The `modem.wrongpincode` alert spells out the SIM PIN.
    return (title: data['title'] as String? ?? 'OVMS', body: maskModemPin(body));
  }

  /// Shows a data-only FCM message from the FCM background isolate, hence with
  /// a plugin instance of its own.
  static Future<void> showDataMessageNotification(RemoteMessage message) async {
    final content = dataMessageContent(message);
    if (content == null) return;

    final plugin = FlutterLocalNotificationsPlugin();
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@drawable/ic_notification'),
      iOS: DarwinInitializationSettings(),
    );
    await plugin.initialize(settings: initSettings);

    await plugin.show(
      id: message.messageId?.hashCode ?? content.body.hashCode,
      title: content.title,
      body: content.body,
      notificationDetails: NotificationDetails(
        android: _androidPushDetails(number: remoteMessageBadgeNumber(message)),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: jsonEncode(message.data),
    );
  }

  /// Decodes a local notification's payload and hands it to
  /// [onNotificationTap].
  ///
  /// The payload is an FCM `message.data` map or the `data` object of a
  /// UnifiedPush push. A malformed or absent one still counts as a tap: the
  /// empty map routes the user to the list.
  void _dispatchTap(String? payload) {
    Map<String, dynamic> data = const {};
    if (payload != null && payload.isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (e) {
        appLog('NotificationService: Unreadable notification payload: $e');
      }
    }
    _postTap(data);
  }

  void _postTap(Map<String, dynamic> data) {
    // Posted, not called directly: on a cold start the first frame is still
    // being built and the handler navigates. A tap with no handler yet is held
    // for the assignment.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final handler = _onNotificationTap;
      if (handler == null) {
        _heldTap = data;
        return;
      }
      handler(data);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _ensureLocalNotificationsInitialized() {
    final pending = _localNotificationsInit ??= _initializeLocalNotifications();
    // A failed initialisation is tried again by the next caller.
    return pending.catchError((Object e, StackTrace stack) {
      if (identical(_localNotificationsInit, pending)) _localNotificationsInit = null;
      Error.throwWithStackTrace(e, stack);
    });
  }

  Future<void> _initializeLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
    const iosInit = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _flutterLocalNotificationsPlugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (resp) => _dispatchTap(resp.payload),
      // Only fires for action buttons, and this app declares none. A plain tap
      // launches the app and is picked up below.
      onDidReceiveBackgroundNotificationResponse: null,
    );

    // A tap that cold-starts the app is delivered here, not through the
    // callback above: the local counterpart of getInitialMessage().
    final launch = await _flutterLocalNotificationsPlugin
        .getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _dispatchTap(launch!.notificationResponse?.payload);
    }
  }

  Future<String?> _getDeviceToken() async {
    try {
      if (Platform.isIOS) {
        final apnsToken =
            await _firebaseMessaging.getAPNSToken().timeout(_tokenTimeout);
        // Truncated: enough to tell two devices apart, not to push to one.
        appLog('APNS token: ${redact(apnsToken)}');
      }
      // A registration token, not the FID of register(): PyOVMS sends to
      // `message.token`, and an FID is a different target.
      // ignore: deprecated_member_use
      return await _firebaseMessaging.getToken().timeout(_tokenTimeout);
    } catch (e) {
      appLog('Error getting device token: $e');
      return null;
    }
  }

  /// Deliberately does nothing. The icon's badge is the server's account-wide
  /// count, delivered with every push and reset by `resetAllBadges`; setting
  /// the local unread count here would overwrite it with another number.
  Future<void> updateBadgeCount(int count) async {}

  /// Takes the badge off the app icon, on start and on every resume.
  ///
  /// iOS has a badge of its own, cleared through the badge channel; its
  /// notifications stay. On Android the launcher's dot and count are the
  /// notifications in the shade, so these are cancelled. The history keeps
  /// all of them.
  Future<void> clearBadge() async {
    try {
      if (!_initialized) {
        appLog("NotificationService: Skipping clearBadge — not initialized yet.");
        return;
      }
      if (_isIOS()) {
        await _badgeChannel.invokeMethod('clearBadge');
        appLog("NotificationService: Cleared badge via method channel.");
      } else {
        await cancelShownPushNotifications(_flutterLocalNotificationsPlugin);
        appLog("NotificationService: Cleared the shown notifications (Android badge).");
      }
    } catch (e) {
      appLog("NotificationService: Error clearing badge: $e");
    }
  }

  /// For marking the history read or clearing it: cancels the shown
  /// notifications on both platforms (on Android the pushes only, as
  /// [clearBadge] does) and clears the iOS badge.
  Future<void> clearAllNotificationsAndBadge() async {
    try {
      if (!_initialized) {
        appLog(
            "NotificationService: Skipping clearAllNotificationsAndBadge — not initialized yet.");
        return;
      }
      if (_isIOS()) {
        await _flutterLocalNotificationsPlugin.cancelAll();
        await _badgeChannel.invokeMethod('clearBadge');
      } else {
        await cancelShownPushNotifications(_flutterLocalNotificationsPlugin);
      }
      appLog(
          "NotificationService: Cleared all notifications and badge.");
    } catch (e) {
      appLog(
          "NotificationService: Error clearing notifications or badge: $e");
    }
  }

  /// Persists the active push service name and updates the in-memory value.
  Future<void> setActivePushServiceName(String name) async {
    _activePushServiceName = name;
    onPushStatusChanged?.call();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('active_push_service', name);
    } catch (e) {
      appLog('NotificationService: Error persisting push service name: $e');
    }
  }

  Future<void> _setUpRegistrationStatus(UpRegistrationStatus status) async {
    _upRegistrationStatus = status;
    onPushStatusChanged?.call();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('up_registration_status', status.index);
    } catch (e) {
      appLog('NotificationService: Error persisting UP registration status: $e');
    }
  }

  Future<void> _setFcmRegistrationStatus(UpRegistrationStatus status) async {
    _fcmRegistrationStatus = status;
    onPushStatusChanged?.call();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('fcm_registration_status', status.index);
    } catch (e) {
      appLog('NotificationService: Error persisting FCM registration status: $e');
    }
  }

  /// Clears the cached registration tokens/endpoints, so the next
  /// [registerDeviceWithPyOvms] or [registerUnifiedPushForVehicle] registers
  /// afresh.
  Future<void> clearRegistrationCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKeyLastRegisteredToken);
      await prefs.remove(_prefsKeyLastRegisteredVehicleId);
      await prefs.remove(_prefsKeyLastRegisteredUpEndpoint);
      await prefs.remove(_prefsKeyLastRegisteredUpVehicleId);
    } catch (e) {
      appLog('NotificationService: Error clearing registration cache: $e');
    }
  }

  /// Maps a UnifiedPush distributor package ID to a human-readable name.
  static String _distributorPackageToName(String pkg) {
    const known = {
      'io.heckel.ntfy': 'ntfy',
      'com.heckel.ntfy': 'ntfy',
      'de.gotify.android': 'Gotify',
      'com.github.gotify': 'Gotify',
      'org.unifiedpush.distributor.nextpush': 'NextPush',
      'org.unifiedpush.distributor.fcm': 'UnifiedPush (FCM)',
      'org.unifiedpush.distributor.googlem8.fcm': 'UnifiedPush (FCM)',
      'im.molly.app': 'Molly',
      'eu.sum7.conversations': 'Conversations',
    };
    return known[pkg] ?? pkg.split('.').last;
  }

  // UnifiedPush (Android only)

  /// Registers the UP callbacks. Called once from [initializeForMain].
  ///
  /// With [announce] the activity is told that its engine now collects the
  /// push events (see [_lifecycleChannel]). Done from `onCollecting`, so a
  /// later failure in [UnifiedPush.initialize] (the distributor lookup) does
  /// not leave the activity unannounced.
  Future<void> _initializeUnifiedPushHandlers({required bool announce}) async {
    try {
      await UnifiedPush.initialize(
        onNewEndpoint: _onUpNewEndpoint,
        onRegistrationFailed: _onUpRegistrationFailed,
        onUnregistered: _onUpUnregistered,
        onMessage: _onUpMessage,
        onTempUnavailable: _onUpTempUnavailable,
        onCollecting: announce ? _announceCollecting : null,
      );
      appLog('NotificationService: UnifiedPush handlers initialized.');
    } catch (e) {
      appLog('NotificationService: UnifiedPush initialization error: $e');
    }
  }

  void _announceCollecting() {
    _lifecycleChannel.invokeMethod<void>('unifiedPushReady').catchError((Object e) {
      appLog('NotificationService: unifiedPushReady not delivered: $e');
    });
  }

  /// Name of the installed UnifiedPush distributor, without registering. Null
  /// if none is installed or off Android.
  Future<String?> getInstalledUnifiedPushDistributorName() async {
    if (!Platform.isAndroid) return null;
    try {
      final hasDistributor = await UnifiedPush.tryUseCurrentOrDefaultDistributor();
      if (!hasDistributor) return null;
      final pkg = await UnifiedPush.getDistributor();
      if (pkg == null || pkg.isEmpty) return null;
      return _distributorPackageToName(pkg);
    } catch (_) {
      return null;
    }
  }

  /// Registers [vehicleId] with the current/default UP distributor. Returns
  /// whether registration was initiated; false off Android or without a
  /// distributor (fall back to FCM).
  Future<bool> registerUnifiedPushForVehicle(String vehicleId) async {
    if (!Platform.isAndroid) return false;

    try {
      final hasDistributor = await UnifiedPush.tryUseCurrentOrDefaultDistributor();
      if (!hasDistributor) {
        appLog('NotificationService: No UnifiedPush distributor available, skipping UP registration.');
        return false;
      }
      final distributorPackage = await UnifiedPush.getDistributor();
      if (distributorPackage != null && distributorPackage.isNotEmpty) {
        final name = _distributorPackageToName(distributorPackage);
        await setActivePushServiceName(name);
        appLog('NotificationService: Using UP distributor: $distributorPackage ($name)');
      }
      await _setUpRegistrationStatus(UpRegistrationStatus.pending);
      await UnifiedPush.register(instance: vehicleId);
      appLog('NotificationService: UnifiedPush registration requested for vehicle $vehicleId.');
      return true;
    } catch (e) {
      appLog('NotificationService: UnifiedPush register error: $e');
      return false;
    }
  }

  /// Registers a new endpoint with the server. Never leaves the status at the
  /// `pending` set by [registerUnifiedPushForVehicle]: a missing server or key,
  /// or an error reading them, is `failed`, which the settings screen shows.
  Future<void> _onUpNewEndpoint(PushEndpoint endpoint, String instance) async {
    final endpointUrl = endpoint.url;
    // Redacted: whoever has an ntfy-style endpoint URL can push to this device.
    appLog('NotificationService: UP new endpoint for vehicle $instance: ${redact(endpointUrl)}');

    try {
      final prefs = await SharedPreferences.getInstance();
      final server = prefs.getString('mqtt_server') ?? '';
      final apiKey = await SecureCredentialStore.readApiKey() ?? '';
      final deviceId = prefs.getString('persistent_mqtt_client_id') ?? '';

      if (server.isEmpty || apiKey.isEmpty) {
        appLog('NotificationService: Cannot register UP endpoint — server/apiKey missing.');
        await _setUpRegistrationStatus(UpRegistrationStatus.failed);
        return;
      }

      await _registerUnifiedPushEndpointWithServer(
        server: server,
        apiKey: apiKey,
        vehicleId: instance,
        endpointUrl: endpointUrl,
        deviceId: deviceId,
        prefs: prefs,
      );
    } catch (e) {
      appLog('NotificationService: UP endpoint not registered: $e');
      await _setUpRegistrationStatus(UpRegistrationStatus.failed);
    }
  }

  /// Test seam: a new endpoint, as the plugin would hand it over.
  @visibleForTesting
  Future<void> debugHandleUnifiedPushEndpoint(String url, String instance) =>
      _onUpNewEndpoint(PushEndpoint(url, null), instance);

  void _onUpRegistrationFailed(FailedReason reason, String instance) {
    appLog('NotificationService: UP registration failed for $instance: $reason');
    _setUpRegistrationStatus(UpRegistrationStatus.failed);
  }

  void _onUpUnregistered(String instance) {
    appLog('NotificationService: UP unregistered for $instance');
  }

  void _onUpTempUnavailable(String instance) {
    appLog('NotificationService: UP temporarily unavailable for $instance');
  }

  /// The UnifiedPush message being handled, or the last one; each waits for the
  /// one before it. The plugin does not wait, and a badge reset behind a push
  /// must cancel after that push is in the shade.
  Future<void> _upMessageChain = Future.value();

  Future<void> _onUpMessage(PushMessage message, String instance) =>
      _upMessageChain = _upMessageChain.then((_) => _handleUpMessage(message));

  /// One UnifiedPush message. Never throws, so the chain above never breaks.
  Future<void> _handleUpMessage(PushMessage message) async {
    try {
      final contentStr = utf8.decode(message.content);
      final data = jsonDecode(contentStr) as Map<String, dynamic>;
      if (isBadgeReset(data)) {
        // Handled natively (`OvmsUnifiedPushService.onMessage`) and passed on
        // only while an earlier push may not be in the shade yet; this cancels
        // it once it is. Not while the app is on screen, as there and for FCM.
        if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
          return;
        }
        await _ensureLocalNotificationsInitialized();
        await cancelShownPushNotifications(_flutterLocalNotificationsPlugin);
        appLog('NotificationService: UP badge reset — shown notifications cancelled.');
        return;
      }
      // Read by type, not cast: a non-string title or message would throw and
      // skip both the shade and the history.
      final rawTitle = data['title'];
      final rawMessage = data['message'];
      final title = rawTitle is String ? rawTitle : 'OVMS';
      // The `modem.wrongpincode` alert spells out the SIM PIN.
      final body = maskModemPin(rawMessage is String ? rawMessage : '');

      // A try of its own: a push that cannot be shown (plugin failure, revoked
      // permission) still belongs in the history.
      try {
        await _ensureLocalNotificationsInitialized();
        await _flutterLocalNotificationsPlugin.show(
          id: contentStr.hashCode,
          title: title,
          body: body,
          notificationDetails: NotificationDetails(
            // UnifiedPush carries the server's count at the top level.
            android: _androidPushDetails(number: pushBadgeNumber(data['badge'])),
          ),
          payload: jsonEncode(data['data'] ?? {}),
        );
      } catch (e) {
        appLog('NotificationService: Could not show UP message: $e');
      }
      final deliver = onUpMessage;
      if (deliver != null) {
        deliver(title, body, data);
      } else {
        // No provider in this engine (headless, or the app's before the
        // provider is wired): filed for import, or the history never sees it.
        await NotificationInbox.depositUnifiedPush(title, body, data);
      }
    } catch (e) {
      appLog('NotificationService: Error handling UP message: $e');
    }
  }

  /// Test seam: one UnifiedPush message, as the plugin would hand it over.
  @visibleForTesting
  Future<void> debugHandleUnifiedPushMessage(PushMessage message) =>
      _onUpMessage(message, 'test');

  /// Whether the server exposes the unified push registration endpoint.
  Future<bool> checkServerUnifiedPushSupport(String server, String apiKey, String vehicleId) async {
    final baseUrl = server.startsWith('http') ? server : 'https://$server';
    try {
      final uri = Uri.parse(
          '$baseUrl/api/v1/vehicles/${_vehicleSegment(vehicleId)}/push/unified');
      final response = await _withServerClient((client) => client
          .head(uri, headers: {'X-API-Key': apiKey})
          .timeout(_httpTimeout));
      if (response.statusCode == 404) {
        appLog('NotificationService: Server does not support UP endpoint (404).');
        return false;
      }
      return true;
    } catch (e) {
      appLog('NotificationService: Could not check UP endpoint support: $e');
      return false;
    }
  }

  /// [id] as one path segment ([apiSegment]). Throws for an empty id, `.` or
  /// `..`: `Uri.parse` resolves dot segments, so `vehicles/..` would address
  /// another endpoint.
  static String _vehicleSegment(Object id) {
    final segment = apiSegment(id);
    if (segment == '..') throw ArgumentError.value(id, 'vehicleId', 'not a path segment');
    return segment;
  }

  Future<void> _registerUnifiedPushEndpointWithServer({
    required String server,
    required String apiKey,
    required String vehicleId,
    required String endpointUrl,
    String deviceId = '',
    required SharedPreferences prefs,
  }) async {
    final baseUrl = server.startsWith('http') ? server : 'https://$server';
    final Uri uri;
    try {
      uri = Uri.parse(
          '$baseUrl/api/v1/vehicles/${_vehicleSegment(vehicleId)}/push/unified');
    } on ArgumentError catch (e) {
      appLog('NotificationService: UP endpoint not registered: $e');
      await _setUpRegistrationStatus(UpRegistrationStatus.failed);
      return;
    }

    final body = <String, String>{'endpoint': endpointUrl};
    if (deviceId.isNotEmpty) body['device_id'] = deviceId;

    try {
      final response = await _withServerClient((client) => client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'X-API-Key': apiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      ).timeout(_httpTimeout));

      if (response.statusCode == 200) {
        appLog('NotificationService: UP endpoint registered with server for $vehicleId.');
        await prefs.setString(_prefsKeyLastRegisteredUpEndpoint, endpointUrl);
        await prefs.setString(_prefsKeyLastRegisteredUpVehicleId, vehicleId);
        await _setUpRegistrationStatus(UpRegistrationStatus.registered);
      } else {
        appLog('NotificationService: Failed to register UP endpoint. Status: ${response.statusCode}, Body: ${redactBody(response.body)}');
        await _setUpRegistrationStatus(UpRegistrationStatus.failed);
      }
    } catch (e) {
      appLog('NotificationService: Error registering UP endpoint with server: $e');
      await _setUpRegistrationStatus(UpRegistrationStatus.failed);
    }
  }

  /// Takes this device off [vehicleId]'s notification targets when the vehicle
  /// is deleted in the app, or the server keeps pushing for it. Rows are found
  /// by the device id the registration sends. Best effort.
  Future<void> unregisterVehicle(String vehicleId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A vehicle added again under this id has to be registered again.
      if (prefs.getString(_prefsKeyLastRegisteredVehicleId) == vehicleId ||
          prefs.getString(_prefsKeyLastRegisteredUpVehicleId) == vehicleId) {
        await clearRegistrationCache();
      }
      if (Platform.isAndroid) {
        try {
          await UnifiedPush.unregister(vehicleId);
        } catch (e) {
          appLog('NotificationService: UnifiedPush unregister failed: $e');
        }
      }
      if (!ServerProfile.isPyovms.value) return;
      final server = storedApiServer(prefs);
      final apiKey = await SecureCredentialStore.readApiKey();
      final deviceId = prefs.getString('persistent_mqtt_client_id') ?? '';
      if (server == null ||
          apiKey == null ||
          apiKey.isEmpty ||
          deviceId.isEmpty) {
        return;
      }
      final baseUrl = server.startsWith('http') ? server : 'https://$server';
      final list = '$baseUrl/api/v1/vehicles/${_vehicleSegment(vehicleId)}'
          '/push/subscriptions';
      final headers = {'Accept': 'application/json', 'X-API-Key': apiKey};
      await _withServerClient((client) async {
        final response = await client
            .get(Uri.parse(list), headers: headers)
            .timeout(_httpTimeout);
        if (response.statusCode != 200) {
          appLog('NotificationService: push targets of a deleted vehicle '
              'not listed (${response.statusCode})');
          return;
        }
        final body = jsonDecode(response.body);
        final rows = body is Map ? body['subscriptions'] : null;
        if (rows is! List) return;
        for (final row in rows) {
          if (row is! Map || row['device_id'] != deviceId) continue;
          final id = row['id'];
          if (id is! int) continue;
          final deleted = await client
              .delete(Uri.parse('$list/$id'), headers: headers)
              .timeout(_httpTimeout);
          appLog('NotificationService: push target of a deleted vehicle '
              'removed (${deleted.statusCode})');
        }
      });
    } catch (e) {
      appLog('NotificationService: a deleted vehicle could not be '
          'unregistered: ${transportErrorText(e)}');
    }
  }

  /// Registers this device's FCM/APNs token with the PyOVMS server.
  Future<void> registerDeviceWithPyOvms({
    required String server,
    required String apiKey,
    required String vehicleId,
  }) async {
    if (apiKey.isEmpty || vehicleId.isEmpty || server.isEmpty) {
      appLog(
          'NotificationService: Cannot register, server, API key or Vehicle ID is missing.');
      return;
    }

    final String? token = await _getDeviceToken();
    if (token == null || token.isEmpty) {
      appLog('NotificationService: Could not get a valid device token.');
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    appLog('NotificationService: Attempting to register device for push notifications with PyOVMS server.');
    appLog('  - Server: $server');
    appLog('  - Vehicle ID: $vehicleId');
    appLog('  - Platform: ${Platform.operatingSystem}');
    appLog('  - Token: ${redact(token)}');

    final deviceId = prefs.getString('persistent_mqtt_client_id') ?? '';
    final baseUrl = server.startsWith('http') ? server : 'https://$server';

    await _setFcmRegistrationStatus(UpRegistrationStatus.pending);

    try {
      final body = <String, String>{
        'token': token,
        if (deviceId.isNotEmpty) 'device_id': deviceId,
      };

      // One client for the whole attempt, fallbacks included.
      final success = await _withServerClient((client) async {
        bool success = await _tryPostEndpoint(
          client,
          '$baseUrl/api/v1/vehicles/${_vehicleSegment(vehicleId)}/push/fcm',
          apiKey, body, prefs, token, vehicleId,
        );

        // Fallbacks for older PyOVMS versions.
        if (!success) {
          success = await _tryPyOvmsEndpoint(client, '$baseUrl/api/v1/push/register', apiKey, vehicleId, token, prefs);
        }
        if (!success) {
          success = await _tryPyOvmsEndpoint(client, '$baseUrl/api/push/register', apiKey, vehicleId, token, prefs);
        }
        if (!success) {
          success = await _tryPyOvmsVehicleUpdate(client, baseUrl, apiKey, vehicleId, token, prefs);
        }
        return success;
      });
      if (!success) {
        appLog('NotificationService: Unable to register push token with PyOVMS server.');
      }

      await _setFcmRegistrationStatus(
          success ? UpRegistrationStatus.registered : UpRegistrationStatus.failed);
    } catch (e) {
      appLog('NotificationService: An error occurred during registration: $e');
      await _setFcmRegistrationStatus(UpRegistrationStatus.failed);
    }
  }

  Future<bool> _tryPostEndpoint(http.Client client, String url, String apiKey, Map<String, String> body, SharedPreferences prefs, String token, String vehicleId) async {
    try {
      final uri = Uri.parse(url);
      final response = await client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'X-API-Key': apiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(body),
      ).timeout(_httpTimeout);
      if (response.statusCode == 200 || response.statusCode == 201) {
        appLog('NotificationService: FCM registered via $url');
        await prefs.setString(_prefsKeyLastRegisteredToken, token);
        await prefs.setString(_prefsKeyLastRegisteredVehicleId, vehicleId);
        return true;
      }
      appLog('NotificationService: $url returned ${response.statusCode}');
      return false;
    } catch (e) {
      appLog('NotificationService: Error posting to $url: $e');
      return false;
    }
  }

  Future<bool> _tryPyOvmsEndpoint(http.Client client, String url, String apiKey, String vehicleId, String token, SharedPreferences prefs) async {
    try {
      final uri = Uri.parse(url);
      final String tokenKey = Platform.isIOS ? 'apns_token' : 'fcm_token';
      final Map<String, dynamic> payload = {
        'vehicle_id': vehicleId,
        tokenKey: token,
        'platform': Platform.operatingSystem,
      };

      final response = await client.post(
        uri,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $apiKey', // Bearer first, X-API-Key as fallback
          'Content-Type': 'application/json',
        },
        body: jsonEncode(payload),
      ).timeout(_httpTimeout);

      if (response.statusCode == 200 || response.statusCode == 201) {
        appLog('NotificationService: Successfully registered token with PyOVMS server at $url');
        await prefs.setString(_prefsKeyLastRegisteredToken, token);
        await prefs.setString(_prefsKeyLastRegisteredVehicleId, vehicleId);
        return true;
      } else if (response.statusCode == 401) {
        // Retry with the X-API-Key header.
        final retryResponse = await client.post(
          uri,
          headers: {
            'Accept': 'application/json',
            'X-API-Key': apiKey,
            'Content-Type': 'application/json',
          },
          body: jsonEncode(payload),
        ).timeout(_httpTimeout);

        if (retryResponse.statusCode == 200 || retryResponse.statusCode == 201) {
          appLog('NotificationService: Successfully registered token with PyOVMS server at $url (X-API-Key)');
          await prefs.setString(_prefsKeyLastRegisteredToken, token);
          await prefs.setString(_prefsKeyLastRegisteredVehicleId, vehicleId);
          return true;
        }
      }

      appLog('NotificationService: Failed to register at $url. Status: ${response.statusCode}, Body: ${redactBody(response.body)}');
      return false;
    } catch (e) {
      appLog('NotificationService: Error trying endpoint $url: $e');
      return false;
    }
  }

  Future<bool> _tryPyOvmsVehicleUpdate(http.Client client, String baseUrl, String apiKey, String vehicleId, String token, SharedPreferences prefs) async {
    try {
      // Find the vehicle first, then update it.
      final vehiclesUri = Uri.parse('$baseUrl/api/v1/vehicles');

      final vehiclesResponse = await client.get(
        vehiclesUri,
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $apiKey',
        },
      ).timeout(_httpTimeout);

      if (vehiclesResponse.statusCode != 200) {
        // Retry with the X-API-Key header.
        final retryResponse = await client.get(
          vehiclesUri,
          headers: {
            'Accept': 'application/json',
            'X-API-Key': apiKey,
          },
        ).timeout(_httpTimeout);

        if (retryResponse.statusCode != 200) {
          return false;
        }

        return await _updatePyOvmsVehicle(client, baseUrl, apiKey, vehicleId, token, prefs, true);
      }

      return await _updatePyOvmsVehicle(client, baseUrl, apiKey, vehicleId, token, prefs, false);

    } catch (e) {
      appLog('NotificationService: Error in vehicle update approach: $e');
      return false;
    }
  }

  Future<bool> _updatePyOvmsVehicle(http.Client client, String baseUrl, String apiKey, String vehicleId, String token, SharedPreferences prefs, bool useApiKey) async {
    try {
      final vehiclesUri = Uri.parse('$baseUrl/api/v1/vehicles');
      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      };

      if (useApiKey) {
        headers['X-API-Key'] = apiKey;
      } else {
        headers['Authorization'] = 'Bearer $apiKey';
      }

      final vehiclesResponse = await client.get(vehiclesUri, headers: headers).timeout(_httpTimeout);

      if (vehiclesResponse.statusCode != 200) {
        return false;
      }

      final List<dynamic> vehicles = jsonDecode(vehiclesResponse.body) as List<dynamic>;
      final vehicleData = vehicles.firstWhere(
        (v) => v['vehicle_id'] == vehicleId || v['id'] == vehicleId,
        orElse: () => null,
      );

      if (vehicleData == null) {
        appLog('NotificationService: Vehicle with ID "$vehicleId" not found on PyOVMS server.');
        return false;
      }

      // An entry with neither id is refused by `_vehicleSegment`.
      final Object vehicleInternalId =
          (vehicleData['id'] ?? vehicleData['vehicle_id'] ?? '') as Object;

      final updateUri =
          Uri.parse('$baseUrl/api/v1/vehicles/${_vehicleSegment(vehicleInternalId)}');
      final String tokenKey = Platform.isIOS ? 'apns_token' : 'fcm_token';
      final Map<String, String> payload = {tokenKey: token};

      final updateResponse = await client.put(
        updateUri,
        headers: headers,
        body: jsonEncode(payload),
      ).timeout(_httpTimeout);

      if (updateResponse.statusCode == 200) {
        appLog('NotificationService: Successfully registered token with PyOVMS server via vehicle update.');
        await prefs.setString(_prefsKeyLastRegisteredToken, token);
        await prefs.setString(_prefsKeyLastRegisteredVehicleId, vehicleId);
        return true;
      } else {
        appLog('NotificationService: Failed to update vehicle. Status: ${updateResponse.statusCode}, Body: ${redactBody(updateResponse.body)}');
        return false;
      }
    } catch (e) {
      appLog('NotificationService: Error updating PyOVMS vehicle: $e');
      return false;
    }
  }

  WidgetService get widgetService => _widgetService;
}
