import 'dart:io';
import 'dart:ui' show PlatformDispatcher;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/mqtt_logger.dart';
import 'package:ovms_connect/core/services/network_monitor_service.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_palette_scope.dart';
import 'package:ovms_connect/presentation/screens/home_screen.dart';
import 'package:ovms_connect/presentation/screens/settings_screen.dart';
import 'package:ovms_connect/presentation/screens/commands_screen.dart';
import 'package:ovms_connect/presentation/screens/console_screen.dart';
import 'package:ovms_connect/presentation/screens/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/notification_inbox.dart';
import 'package:ovms_connect/core/services/unified_push.dart' show kUnifiedPushBackgroundArg;
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:ovms_connect/core/services/pyovms_api_service.dart';
import 'package:ovms_connect/core/services/routing_availability_service.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/map_screen.dart';
import 'package:ovms_connect/presentation/screens/notifications_screen.dart';
import 'package:app_links/app_links.dart';
import 'package:ovms_connect/platform_channels/shortcuts_channel.dart';
import 'dart:async';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/command_execution_service.dart';
import 'package:ovms_connect/core/services/module_shell.dart'
    show containsShellControlCharacter;
import 'package:ovms_connect/core/services/shortcuts_manager_service.dart';
import 'package:ovms_connect/presentation/widgets/command_execution_progress_dialog.dart';
import 'package:ovms_connect/presentation/widgets/deep_link_command_dialog.dart';
import 'package:ovms_connect/presentation/widgets/pin_entry_dialog.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_image_warmer.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/developer_mode.dart';
import 'package:ovms_connect/core/utils/platform_channel_retry.dart';
import 'package:ovms_connect/core/services/auto_backup_scheduler.dart';
import 'package:ovms_connect/core/services/config_backup_service.dart';

const String prefsKeyPersistentClientId = 'persistent_mqtt_client_id';

/// Switches to the saved vehicle an `ovms://vehicle?id=` link names (a home
/// screen widget's tap). Returns true once that vehicle is active, false for an
/// unknown id or a switch a newer one superseded.
///
/// Only saved vehicles: anything can open such a link, and an unknown id would
/// otherwise be added, subscribed and sent the next command, PIN included.
@visibleForTesting
Future<bool> switchToSavedVehicleForLink(
    OvmsDataProvider provider, String vehicleId) async {
  final vehicle =
      provider.savedVehicles.where((v) => v.id == vehicleId).firstOrNull;
  if (vehicle == null) {
    appLog('AppInitializer: Vehicle link names no saved vehicle '
        '(${vehicleId.length} chars); ignored');
    return false;
  }
  appLog('AppInitializer: Setting active vehicle to ${vehicle.id}');
  if (!await provider.setActiveVehicle(vehicle)) {
    appLog('AppInitializer: Switch to ${vehicle.id} superseded; tap target dropped');
    return false;
  }
  return true;
}

/// Whether an `ovmsconnect://execute` link's [params] carry a control character
/// (below 0x20, or DEL) where it would reach the module shell or the
/// confirmation.
///
/// The module ends a command at a line break, inside quotes too, so the text
/// could hide a second command. Such a link is refused before anyone is asked.
@visibleForTesting
bool deepLinkCarriesControlCharacter(Map<String, String> params) =>
    ['command', 'pin', 'commandName', 'vehicle'].any(
        (key) => containsShellControlCharacter(params[key] ?? ''));

Future<String> _getOrGeneratePersistentClientId(SharedPreferences prefs) async {
  String? clientId = prefs.getString(prefsKeyPersistentClientId);
  if (clientId == null || clientId.isEmpty) {
    clientId = const Uuid().v4();
    try {
      await prefs.setString(prefsKeyPersistentClientId, clientId);
    } catch (e, s) {
      // This run still has an id; the next start makes another.
      _logStartupFailure('the client id could not be stored', e, s);
    }
    appLog('Generated new persistent client ID: $clientId');
  } else {
    appLog('Using existing persistent client ID: $clientId');
  }
  return clientId;
}

/// Stack frames of an uncaught error that go into the log: enough to find the
/// call site without filling the in-app ring buffer.
const int _loggedStackFrames = 20;

/// An uncaught error as text for the exportable log.
///
/// [transportErrorText] strips the `apikey=` from request URIs. A
/// [FormatException] gives its message alone: its `toString` quotes the source,
/// which may be a response body with a fresh key.
String _describeUncaught(String what, Object error, StackTrace? stack) {
  final text = switch (error) {
    FormatException(:final message) => 'FormatException: $message',
    _ => transportErrorText(error),
  };
  final frames = stack?.toString().trimRight().split('\n') ?? const <String>[];
  final shown = frames.take(_loggedStackFrames).join('\n');
  final more = frames.length > _loggedStackFrames
      ? '\n… ${frames.length - _loggedStackFrames} more frames'
      : '';
  return redactQueryCredentials('$what: $text${shown.isEmpty ? '' : '\n$shown'}$more');
}

/// How long an optional start-up step may hold the first frame.
const Duration _startupStepTimeout = Duration(seconds: 8);

void _logStartupFailure(String what, Object error, StackTrace stack) {
  OvmsMqttLogger.log(_describeUncaught('STARTUP: $what', error, stack));
}

/// Logs every uncaught error to [OvmsMqttLogger] (in-app log, system log,
/// export file) and then passes it on, so console output and the debug error
/// screen are unchanged.
void _installErrorReporting() {
  final presentError = FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    // The framework keeps silent errors quiet in a release build.
    if (!details.silent) {
      try {
        OvmsMqttLogger.log(_describeUncaught(
            'FLUTTER-ERROR${details.library == null ? '' : ' (${details.library})'}',
            details.exception,
            details.stack));
      } catch (_) {
        // Reporting an error must never raise one.
      }
    }
    presentError?.call(details);
  };
  final previous = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    try {
      OvmsMqttLogger.log(_describeUncaught('UNCAUGHT', error, stack));
    } catch (_) {
      // As above.
    }
    // Not handled: the engine reports it too.
    return previous?.call(error, stack) ?? false;
  };
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {

  try {
    await Firebase.initializeApp();
    appLog("Background handler: Processing message ${message.messageId}");

    final data = message.data;
    if (data.isNotEmpty &&
        (data.containsKey('widget_update') ||
         (data.containsKey('type') && data['type'] == 'widget_update'))) {

      appLog("Background handler: Processing widget update for ${Platform.operatingSystem}");

      // The native widget refresh (WorkManager, Timeline) fetches from the API
      // itself.
      appLog("Background handler: Ignoring widget update (now handled by API fetch)");

      return;
    }

    // Another device of the account opened the app, so the notifications in the
    // shade go; on Android they *are* the launcher's dot and count. iOS applies
    // the reset itself (`aps.badge = 0`) and does not run this handler, since
    // the server sends no `content-available`.
    if (NotificationService.isBadgeReset(data)) {
      if (!Platform.isIOS) {
        await NotificationService.cancelShownNotificationsInBackground();
      }
      return;
    }

    if (message.notification == null) {
      // The OS does not display data-only pushes.
      await NotificationService.showDataMessageNotification(message);
    }
    // This isolate has no provider, so the push is filed for the app to import
    // into the history. The FCM messageId is kept as the entry's id, so a later
    // tap is recognised.
    await NotificationInbox.depositRemoteMessage(message);
  } catch (e) {
    appLog("Background handler: Error: $e");
  }
}

/// The whole app when UnifiedPush starts it for a push without an activity
/// ([kUnifiedPushBackgroundArg]): only the notification channel and the
/// UnifiedPush callbacks, no widget tree and no connection.
/// `NotificationService` files each push in the [NotificationInbox] for the app
/// to import.
///
/// The callbacks stay live as long as the engine, which `UnifiedPushEngines`
/// (`OvmsUnifiedPushService.kt`) holds until the activity's or the next
/// headless engine takes over. The *service* is unbound five seconds after its
/// first event.
Future<void> _runUnifiedPushReceiver() async {
  appLog('UnifiedPush receiver: started without an activity');
  // The handlers first: a push is waiting within the native side's start-up
  // grace and wake lock, and UnifiedPush does not need Firebase.
  try {
    await NotificationService().initializeForMain(headless: true);
  } catch (e) {
    appLog('UnifiedPush receiver: initialisation failed: $e');
  }
  // Only for plugins in this engine that expect it; a failure does not affect
  // the push.
  try {
    await Firebase.initializeApp();
  } catch (e) {
    appLog('UnifiedPush receiver: Firebase unavailable: $e');
  }
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Silences `debugPrint` in the framework and plugins; the app's own
  // diagnostics use `appLog`. Tied to `logsEnabled`, not `kDebugMode`, so a
  // release build with OVMS_DEBUG_TOOLS=true reports plugin output too.
  if (!logsEnabled) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  // Before anything can fail, and before the headless UnifiedPush branch, which
  // runs in this isolate too.
  _installErrorReporting();

  // Android only: the UnifiedPush plugin starts its own engine for a push that
  // arrives while no activity is running.
  if (args.contains(kUnifiedPushBackgroundArg)) {
    await _runUnifiedPushReceiver();
    return;
  }

  // Draw behind the system bars on every version, as Android 16 enforces.
  // Layouts read the real inset: `withBottomSystemInset` for scrolling lists,
  // `SafeArea` elsewhere. Bar icon colors come from `systemOverlayStyle` in
  // AppThemes.build.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));

  await _launch();
}

/// Everything up to and including the first frame.
///
/// Every step fails on its own and is logged, because the native splash stays
/// up until `runApp` draws. Only the preferences are indispensable: without
/// them [_StartupFailureApp] is shown and tries again from here.
Future<void> _launch() async {
  // Logging, preferences and Firebase have no order between them, so they start
  // together. Handed to `Future.wait` at once: a future that fails before
  // anything listens would be reported as an unhandled zone error.
  final prefsReady = SharedPreferences.getInstance();
  // The developer mode is a preference, so file logging waits for the store. A
  // store that cannot be read fails below, through `prefsReady`.
  final loggingReady = prefsReady
      .then(loadDeveloperMode, onError: (Object _) {})
      .then((_) => OvmsMqttLogger.initFileLogging());
  // Must be up before anything below uses FirebaseMessaging. A failure costs
  // the pushes, not the app; the timeout is there because nothing is drawn
  // before this ends.
  final firebaseReady = Firebase.initializeApp()
      .timeout(_startupStepTimeout)
      .then<void>((_) {},
          onError: (Object e, StackTrace s) =>
              _logStartupFailure('Firebase could not be initialised', e, s));
  final SharedPreferences prefs;
  try {
    await Future.wait([loggingReady, prefsReady, firebaseReady]);
    prefs = await prefsReady;
  } catch (e, s) {
    _logStartupFailure('the settings could not be read', e, s);
    runApp(const _StartupFailureApp());
    return;
  }

  try {
    // One-time migration of the old 'custom_server_type' pref into
    // 'server_type'.
    if (!prefs.containsKey(ServerProfile.prefsKey) &&
        prefs.containsKey('mqtt_server')) {
      final server = prefs.getString('mqtt_server') ?? '';
      final oldType = prefs.getString('custom_server_type');
      final wasPyovms = server.contains('turboserv') || oldType == 'pyovms';
      await ServerProfile.write(
          wasPyovms ? ServerKind.pyovms : ServerKind.mqtt, prefs);
    }
    // Seeds the live server type that PyOVMS-only features depend on.
    await ServerProfile.load(prefs);
  } catch (e, s) {
    _logStartupFailure('the server profile could not be loaded', e, s);
  }

  // Moves an old plaintext API key into the Keystore/Keychain (idempotent) and
  // warms the cache before the connection path asks for it. Overlaps with the
  // client id below. Bounded: a Keystore that hangs must not hold the first
  // frame; the connection path reads the key again.
  final credentialsReady = SecureCredentialStore.readApiKey()
      .timeout(_startupStepTimeout)
      .then<void>((_) {},
          onError: (Object e, StackTrace s) =>
              _logStartupFailure('the API key could not be read', e, s));
  final clientIdReady = _getOrGeneratePersistentClientId(prefs);
  await Future.wait([credentialsReady, clientIdReady]);

  try {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  } catch (e, s) {
    _logStartupFailure('the background message handler could not be registered', e, s);
  }

  // Not initialized here: the first frame does not need it, and the permission
  // prompt would cover a blank screen. AppInitializer does it afterwards
  // (_startNotifications).
  final notificationService = NotificationService();

  final String persistentClientId = await clientIdReady;
  final hasMqttSettings = prefs.getString('mqtt_server')?.isNotEmpty ?? false;
  final Widget initialScreen = hasMqttSettings ? const HomeScreen() : const WelcomeScreen();

  // One /route probe per app start; the map screens only read the result.
  unawaited(RoutingAvailabilityService.ensureChecked());

  runApp(MyApp(
    prefs: prefs,
    initialScreen: initialScreen,
    persistentClientId: persistentClientId,
    notificationService: notificationService,
  ));
}

/// Drawn instead of the app when its preferences cannot be read. The button
/// runs [_launch] again, which replaces this with the app.
class _StartupFailureApp extends StatefulWidget {
  const _StartupFailureApp();

  @override
  State<_StartupFailureApp> createState() => _StartupFailureAppState();
}

class _StartupFailureAppState extends State<_StartupFailureApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    await _launch();
    // Still mounted: the settings failed again and runApp put up a new copy.
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        final theme = Theme.of(context);
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline,
                        size: 48, color: theme.colorScheme.error),
                    const SizedBox(height: 16),
                    Text(l10n.startup_failedTitle,
                        style: theme.textTheme.titleLarge,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    Text(l10n.startup_failedMessage,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _retrying ? null : _retry,
                      child: Text(l10n.startup_retry),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class MyApp extends StatelessWidget {
  final SharedPreferences prefs;
  final Widget initialScreen;
  final String persistentClientId;
  final NotificationService notificationService;

  const MyApp({
    super.key,
    required this.prefs,
    required this.initialScreen,
    required this.persistentClientId,
    required this.notificationService,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<NotificationService>.value(
          value: notificationService,
        ),
        Provider<WidgetService>(
          create: (_) {
            final widgetService = WidgetService();
            widgetService.initialize();
            return widgetService;
          },
          dispose: (_, widgetService) => widgetService.dispose(),
        ),
        Provider<NetworkMonitorService>(
          create: (_) {
            final networkMonitor = NetworkMonitorService();
            // Synchronous, so the initial state is there at once.
            networkMonitor.initializeSync();
            return networkMonitor;
          },
          dispose: (_, service) => service.dispose(),
        ),
        ChangeNotifierProvider<AppSettingsProvider>(
          create: (context) => AppSettingsProvider(
            prefs: prefs,
            widgetService: context.read<WidgetService>(),
          ),
        ),
        Provider<MqttService>(
          create: (context) => MqttService(
            persistentClientId: persistentClientId,
            networkMonitor: context.read<NetworkMonitorService>(),
          ),
          dispose: (_, service) => service.dispose(),
        ),
        ChangeNotifierProvider<OvmsDataProvider>(
          create: (context) {
            return OvmsDataProvider(
              context.read<MqttService>(),
              context.read<NotificationService>(),
              context.read<WidgetService>(),
              persistentClientId,
              context.read<AppSettingsProvider>(),
            );
          },
        ),
        // Owns the backup collect/apply service. Started from AppInitializer
        // once the providers have loaded; a ChangeNotifier so the backup screen
        // can show its last run.
        ChangeNotifierProvider<AutoBackupScheduler>(
          create: (context) {
            final dataProvider = context.read<OvmsDataProvider>();
            final settings = context.read<AppSettingsProvider>();
            return AutoBackupScheduler(
              prefs: prefs,
              provider: dataProvider,
              settings: settings,
              backupService: ConfigBackupService(
                prefs: prefs,
                provider: dataProvider,
                settings: settings,
              ),
            );
          },
        ),
      ],
      child: AppInitializer(
        initialScreen: initialScreen,
      ),
    );
  }
}

class AppInitializer extends StatefulWidget {
  final Widget initialScreen;

  const AppInitializer({
    super.key,
    required this.initialScreen,
  });

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> with WidgetsBindingObserver {
  static const platform = MethodChannel('com.crashoverride.ovms/deeplink');

  OvmsDataProvider? _ovmsProvider;
  NotificationService? _notificationService;
  AutoBackupScheduler? _autoBackupScheduler;
  bool _notificationsReady = false;

  /// Whether the background work of [didChangeAppLifecycleState] has run since
  /// the last `resumed`.
  bool _inBackground = false;
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;

  /// Deep-linked commands being confirmed or executed, keyed by the full URI
  /// ([_handleDeepLink]).
  final Set<String> _deepLinksInFlight = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ovmsProvider = Provider.of<OvmsDataProvider>(context, listen: false);
    _notificationService = Provider.of<NotificationService>(context, listen: false);
    _autoBackupScheduler = Provider.of<AutoBackupScheduler>(context, listen: false);
    _appLinks = AppLinks();

    ShortcutsChannel.initialize(
      provider: _ovmsProvider!,
      notificationsPlugin: _notificationService!.notificationsPlugin,
      onPinRequired: _promptForShortcutPin,
      onCommandStarted: _showShortcutCommandProgress,
    );

    // Shortcuts are signed over the custom command they run. Older ones carry
    // the bare token and are re-signed once the commands are loaded.
    final provider = _ovmsProvider!;
    ShortcutsManagerService.customCommandSource = () => provider.customCommands;
    unawaited(_upgradeLegacyShortcuts(provider));

    _initDeepLinks();

    // After the first frame: none of it draws, and the permission prompt must
    // not cover a blank screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _startNotifications());
    // Waits for the providers itself, then uploads a snapshot left over from
    // the previous session.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_autoBackupScheduler?.start() ?? Future.value());
    });

    _setupInteractedMessage();
    _resetServerBadgeCount();
    _setupWidgetTapHandler();
  }

  /// Notification setup, kept off the launch path because it takes several
  /// platform round trips and shows the OS permission prompt. Anything that
  /// needs it finished checks [_notificationsReady].
  Future<void> _startNotifications() async {
    if (!mounted) return;
    final service = _notificationService;
    if (service == null) return;

    await service.initializeForMain();

    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
        announcement: false,
        carPlay: false,
        criticalAlert: false,
      );
    } catch (e) {
      appLog('AppInitializer: notification permission request failed: $e');
    }

    if (!mounted) return;
    // Must be set before initializeForAppLifecycle, which at once dispatches
    // the tap on a local notification that cold-started the app.
    service.onNotificationTap = _handleLocalNotificationTap;
    await service.initializeForAppLifecycle(
      onForegroundMessage: (RemoteMessage message) {
        _ovmsProvider?.addPushNotification(message);
      },
    );

    _notificationsReady = true;
    appLog('AppInitializer: notifications are ready.');
    if (!mounted) return;
    _ovmsProvider?.clearAppBadge();
  }

  /// Re-signs command shortcuts that still carry the bare token
  /// ([ShortcutsManagerService.upgradeLegacyShortcuts]), once the custom
  /// commands they may name are loaded.
  Future<void> _upgradeLegacyShortcuts(OvmsDataProvider provider) async {
    try {
      await provider.initializationComplete;
      if (!mounted) return;
      await ShortcutsManagerService.upgradeLegacyShortcuts(
          provider.customCommands);
    } catch (e) {
      appLog('AppInitializer: Re-signing shortcuts failed: $e');
    }
  }

  void _setupWidgetTapHandler() {
    platform.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final String? uriString = call.arguments as String?;
        if (uriString != null) {
          final uri = Uri.tryParse(uriString);
          appLog('AppInitializer: Deep link received from native: '
              '${uri == null ? '<unparsable, ${uriString.length} chars>' : _redactedLink(uri)}');
          if (uri != null) {
            _handleWidgetUri(uri);
          }
        }
      }
    });

    // Set when the app was launched from a widget.
    _checkInitialDeepLink();
  }

  Future<void> _checkInitialDeepLink() async {
    try {
      // No fixed delay: the channel is registered in configureFlutterEngine /
      // didFinishLaunching, and the retry waits for exactly that.
      final String? initialUriString = await invokeWithChannelRetry(
        () => platform.invokeMethod<String>('getInitialUri'),
        label: 'AppInitializer',
      );
      if (initialUriString != null && initialUriString.isNotEmpty) {
        final uri = Uri.tryParse(initialUriString);
        appLog('AppInitializer: Initial deep link: '
            '${uri == null ? '<unparsable, ${initialUriString.length} chars>' : _redactedLink(uri)}');
        if (uri != null) {
          _handleWidgetUri(uri);
        }
      } else {
        appLog('AppInitializer: No initial deep link');
      }
    } catch (e) {
      appLog('AppInitializer: Error checking initial deep link: $e');
    }
  }

  void _handleWidgetUri(Uri? uri) {
    if (uri == null) {
      appLog('AppInitializer: Widget tapped but no URI provided');
      return;
    }

    appLog('AppInitializer: Handling widget URI: ${_redactedLink(uri)}');

    // Expected: ovms://vehicle?id=vehicleId[&open=target], where the target is
    // what the widget's settings chose for a tap (HomeScreen.widgetTapTarget).
    if (uri.scheme == 'ovms' && uri.host == 'vehicle') {
      final vehicleId = uri.queryParameters['id'];
      if (vehicleId != null && vehicleId.isNotEmpty) {
        appLog('AppInitializer: Switching to vehicle: $vehicleId');
        _switchToVehicleFromWidget(vehicleId, uri.queryParameters['open']);
      } else {
        appLog('AppInitializer: No vehicle ID in widget URI');
      }
    } else {
      appLog('AppInitializer: Unrecognized widget URI format: ${_redactedLink(uri)}');
    }
  }

  Future<void> _switchToVehicleFromWidget(String vehicleId, String? open) async {
    // `_ovmsProvider` is set in initState, but the vehicle list loads
    // asynchronously. The completion future also settles for an install without
    // vehicles.
    final provider = _ovmsProvider;
    if (provider == null) {
      appLog('AppInitializer: OvmsProvider missing, cannot switch vehicle');
      return;
    }
    await provider.initializationComplete;
    if (!mounted) return;

    appLog('AppInitializer: Provider ready, switching to vehicle: $vehicleId');

    // If a newer switch replaced this one, its target view would open over
    // another car.
    if (!await switchToSavedVehicleForLink(provider, vehicleId)) return;

    // Back to the existing shell, not a new one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = AppMaterial.navigatorKey.currentState;
      if (mounted && navigator != null) {
        HomeScreen.bringToFront(navigator);
      }
      // After the navigation, so the shell that ends up on top takes it.
      if (open != null && open.isNotEmpty) {
        HomeScreen.widgetTapTarget.value = open;
      }
    });
  }

  Future<void> _setupInteractedMessage() async {
    RemoteMessage? initialMessage = await FirebaseMessaging.instance.getInitialMessage();

    if (initialMessage != null) {
      // Not awaited: it waits for the provider, and the tap listener below must
      // be registered meanwhile.
      unawaited(_handleMessageInteraction(initialMessage).catchError((Object e) {
        appLog('AppInitializer: Opening the tapped notification failed: $e');
      }));
    }

    FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageInteraction);
  }

  Future<void> _handleMessageInteraction(RemoteMessage message) async {
    appLog("AppInitializer: Handling message interaction from notification tap");
    _ovmsProvider?.addPushNotification(message);
    await _openNotificationsFromTap();
  }

  /// A tap on a notification this app displayed itself.
  ///
  /// Unlike [_handleMessageInteraction] this does **not** add it to the
  /// history: the foreground and UnifiedPush handlers have recorded it, or the
  /// background receivers filed it in the [NotificationInbox].
  Future<void> _handleLocalNotificationTap(Map<String, dynamic> data) async {
    appLog("AppInitializer: Handling local notification tap");
    await _openNotificationsFromTap();
  }

  /// The shared tail of both tap paths: waits until the app is usable, then
  /// shows the notifications.
  Future<void> _openNotificationsFromTap() async {
    final provider = _ovmsProvider;

    // The vehicle list must be loaded, or the reconnect below uses a stale
    // state.
    await provider?.initializationComplete;
    if (!mounted) return;

    if (provider?.connectionStatus == OvmsMqttState.disconnected) {
      appLog("AppInitializer: Attempting to reconnect after push notification launch");
      // Not awaited: the notification screen opens while it connects.
      unawaited(provider?.reconnect().catchError((Object e) {
        appLog('AppInitializer: Reconnect after notification tap failed: $e');
      }));
    }
    AppMaterial.navigatorKey.currentState?.pushNamed('/notifications');
  }

  Future<void> _resetServerBadgeCount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final server = prefs.getString('mqtt_server');
      final apiKey = await SecureCredentialStore.readApiKey();

      if (server == null || server.isEmpty || apiKey == null || apiKey.isEmpty) {
        appLog('AppInitializer: Skipping badge reset - no server configured');
        return;
      }

      if (!ServerProfile.isPyovms.value) {
        appLog('AppInitializer: Skipping badge reset - plain MQTT server has no badge API');
        return;
      }

      // Non-null, as the server is stored (checked above). The factory adds the
      // certificate exemption the user granted.
      final apiService = PyovmsApiService.forStoredServer(prefs)!;

      appLog('AppInitializer: Resetting badge count on server $server');
      final success = await apiService.resetAllBadges(apiKey,
          deviceId: prefs.getString(prefsKeyPersistentClientId));

      if (success) {
        appLog('AppInitializer: Successfully reset server badge count');
      } else {
        appLog('AppInitializer: Failed to reset server badge count');
      }

      apiService.dispose();
    } catch (e) {
      appLog('AppInitializer: Error resetting server badge count: $e');
    }
  }

  /// Listens for deep links from shortcuts and automations.
  ///
  /// The stream is the only source: app_links replays the cold-start link to
  /// its first listener, so an additional `getInitialLink()` would run the
  /// command twice.
  void _initDeepLinks() {
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) {
      appLog("AppInitializer: Received deep link: ${_redactedLink(uri)}");
      _handleDeepLink(uri);
    }, onError: (err) {
      appLog("AppInitializer: Deep link error: $err");
    });
  }

  /// The link with its secrets masked, since app logs get exported: it can
  /// carry the vehicle PIN and a shortcut token, and the raw `command` a PIN
  /// too (`config set modem pincode …`). See [redactDeepLink].
  static String _redactedLink(Uri uri) => redactDeepLink(uri);

  /// Handles a deep link that executes a command:
  /// ovmsconnect://execute?vehicle=X&command=Y&commandName=Z&pin=P&background=true
  ///
  /// `pin` is accepted for existing automations but should be left out, since
  /// the URL is visible to whatever opened it; the app then prompts.
  Future<void> _handleDeepLink(Uri uri) async {
    if (uri.scheme != 'ovmsconnect') {
      appLog("AppInitializer: Unknown URI scheme: ${uri.scheme}");
      return;
    }

    if (uri.host == 'execute' || uri.path == '/execute') {
      // Whatever delivers the link, the same command never runs twice at once.
      final linkKey = uri.toString();
      if (!_deepLinksInFlight.add(linkKey)) {
        appLog("AppInitializer: Deep link already running, ignoring duplicate: ${_redactedLink(uri)}");
        return;
      }
      try {
        final params = uri.queryParameters;
        final vehicleId = params['vehicle'];
        final commandString = params['command'];
        final commandName = params['commandName'];
        final pin = params['pin'];
        final background = params['background'] == 'true';

        // The raw form can be any shell command, `config set` included; of the
        // PIN only its presence is logged.
        appLog("AppInitializer: Command from deep link - vehicle: $vehicleId, name: $commandName, command: ${commandString == null ? null : redactShellCommand(commandString)}, pin: ${pin == null ? 'none' : 'given'}, background: $background");

        // A line break would be a second command the confirmation does not
        // show. Refused whatever else the link says.
        if (deepLinkCarriesControlCharacter(params)) {
          appLog("AppInitializer: Deep link carries a control character — refused");
          return;
        }

        // The intent filter is BROWSABLE, so any app or web page can open this
        // link, and the raw-command form requires no PIN. Ask, unless the link
        // is signed or the user opted into unattended runs.
        if (!await _isDeepLinkCommandAuthorized(params)) {
          appLog("AppInitializer: Deep link command declined by user");
          return;
        }

        // Connecting and waiting for the module takes a while; show what the
        // app was opened for.
        final progress = _showCommandProgress(
          vehicleId: vehicleId,
          commandLabel: commandName ?? commandString ?? '',
        );

        final result = await ShortcutsChannel.executeCommandFromDeepLink(
          vehicleId: vehicleId,
          commandName: commandName,
          commandString: commandString,
          pin: pin,
          onPinRequired: _promptForDeepLinkPin,
          onProgress: progress?.report,
        );
        progress?.finish(result);

        appLog("AppInitializer: Command execution completed - success: ${result.success}, message: ${result.message}");

        // Background mode: minimize the app once the command completed.
        if (background) {
          appLog("AppInitializer: Background mode - minimizing app after command completion");
          // Gives the result notification time to appear.
          await Future.delayed(const Duration(milliseconds: 1000));
          // Otherwise the dialog would report a stale run at the next launch.
          progress?.close();
          if (mounted) {
            unawaited(SystemChannels.platform
                .invokeMethod<void>('SystemNavigator.pop')
                .catchError((Object e) {
              appLog('AppInitializer: Leaving the app failed: $e');
            }));
          }
        }
      } finally {
        _deepLinksInFlight.remove(linkKey);
      }
    } else {
      appLog("AppInitializer: Unknown deep link path: ${uri.host}${uri.path}");
    }
  }

  /// Whether a deep-linked command may run.
  ///
  /// True without asking when the link carries a signature this install made
  /// over exactly what it runs ([CommandExecutionService.isSignedLink]), or
  /// when the user turned on unattended execution. A bare shortcut token proves
  /// nothing. Otherwise the user must confirm; if the UI is not up yet, the
  /// command is refused rather than run unseen.
  Future<bool> _isDeepLinkCommandAuthorized(Map<String, String> params) async {
    final provider = _ovmsProvider;
    if (!mounted || provider == null) return false;
    // Loads the custom commands that signature and confirmation are checked
    // against.
    await provider.initializationComplete;
    if (!mounted) return false;
    if (await CommandExecutionService.isSignedLink(
        params, provider.customCommands)) {
      appLog("AppInitializer: Deep link carries a valid shortcut signature");
      return true;
    }
    if (!mounted) return false;
    if (context.read<AppSettingsProvider>().allowUnattendedDeepLinks) {
      return true;
    }

    final dialogContext = AppMaterial.navigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) {
      appLog(
          "AppInitializer: No navigator for deep link confirmation — refusing");
      return false;
    }

    // Show what a custom command runs, not its name alone: the name comes from
    // the link, the command from what is saved under it.
    final commandName = params['commandName'];
    final customText = commandName == null
        ? null
        : CommandExecutionService.findCustomCommandByName(
                provider.customCommands, commandName)
            ?.commandString;
    return showDeepLinkCommandDialog(
      dialogContext,
      vehicleId: params['vehicle'],
      commandLabel: customText == null
          ? commandName ?? params['command'] ?? ''
          : '$commandName: $customText',
    );
  }

  /// The progress dialog for a command from an intent (Siri, the Shortcuts app,
  /// an Android intent). Only while the app is on screen: a dialog pushed in
  /// the background would be found on the next launch.
  CommandProgressController? _showShortcutCommandProgress({
    String? vehicleId,
    required String commandLabel,
  }) {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      appLog("AppInitializer: Command started while not in the foreground — no progress dialog");
      return null;
    }
    return _showCommandProgress(
      vehicleId: vehicleId,
      commandLabel: commandLabel,
    );
  }

  /// Shows "this command is running" over the current screen and returns the
  /// handle for its stages and result, or null when there is no navigator.
  ///
  /// The controller is disposed with the dialog and its mutators are no-ops
  /// afterwards, so a command may outlive its dialog.
  CommandProgressController? _showCommandProgress({
    String? vehicleId,
    required String commandLabel,
  }) {
    final dialogContext = AppMaterial.navigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) {
      appLog("AppInitializer: No navigator for the command progress dialog");
      return null;
    }
    final controller = CommandProgressController();
    showCommandExecutionProgressDialog(
      dialogContext,
      controller: controller,
      vehicleId: vehicleId,
      commandLabel: commandLabel,
    ).whenComplete(controller.dispose);
    return controller;
  }

  /// PIN prompt for a command from Siri or the Shortcuts app. Only while the
  /// app is on screen; in the background the command fails with the "needs a
  /// PIN" message instead of waiting on an invisible dialog.
  Future<String?> _promptForShortcutPin() async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      appLog("AppInitializer: PIN required but app is not in the foreground");
      return null;
    }
    return _promptForDeepLinkPin();
  }

  /// PIN prompt for a PIN-protected command that arrived without one, so
  /// automations need not carry it in the URL.
  Future<String?> _promptForDeepLinkPin() async {
    final dialogContext = AppMaterial.navigatorKey.currentContext;
    if (dialogContext == null) return null;
    final l10n = AppLocalizations.of(dialogContext);
    return showPinEntryDialog(
      dialogContext,
      title: l10n?.deepLink_pinTitle,
      message: l10n?.deepLink_pinMessage,
    );
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    // Lifecycle transitions correlate strongly with MQTT drops and reconnects.
    OvmsMqttLogger.log('OS-LIFECYCLE: ${state.name}');
    if (state != AppLifecycleState.resumed) {
      // Force buffered log lines to disk now: the flush timer is suspended
      // while paused.
      OvmsMqttLogger.flush();
    }
    if (mounted && _ovmsProvider != null) {
      switch (state) {
        case AppLifecycleState.resumed:
          appLog("App Resumed");
          _inBackground = false;
          _ovmsProvider!.setAppInBackgroundStatus(false);
          // Pushes the background receivers showed meanwhile.
          unawaited(_ovmsProvider!.importPendingNotifications());
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_notificationsReady) {
              _ovmsProvider!.clearAppBadge();
              _resetServerBadgeCount();
            } else {
              appLog("AppInitializer: Skipping badge clear on resume — notifications not ready yet.");
            }
          });
          break;
        case AppLifecycleState.inactive:
          // Transient on iOS (notification center, Face ID, app switcher
          // gesture): ignored to avoid spurious reconnects.
          appLog("App Inactive (transient, ignoring)");
          break;
        case AppLifecycleState.hidden:
          // Never stands alone on Android and iOS: `paused` follows on the way
          // down. On the way up (paused → hidden → inactive → resumed) signing
          // off here would reset the MQTT background clock just before the
          // resume reads it.
          appLog("App Hidden");
          break;
        case AppLifecycleState.paused:
        case AppLifecycleState.detached:
          appLog("App ${state.name}");
          // `detached` comes after `paused`; run this once per transition.
          if (_inBackground) break;
          _inBackground = true;
          _ovmsProvider!.setAppInBackgroundStatus(true);
          // Pushes that arrived while the app was open were seen; the server
          // would otherwise count them into the next badge.
          unawaited(_resetServerBadgeCount());
          // On Android the notifications the app posted meanwhile are the
          // launcher's dot, so they go too. iOS kept no badge for them (`badge:
          // false`).
          if (_notificationsReady) _ovmsProvider!.clearAppBadge();
          // The auto-backup trigger. Not on `inactive`, which iOS also sends
          // for Face ID and the app switcher gesture.
          unawaited(_autoBackupScheduler?.flushIfDirty() ?? Future.value());
          break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppMaterial(initialScreen: widget.initialScreen);
  }
}

class AppMaterial extends StatelessWidget {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  const AppMaterial({
    super.key,
    required this.initialScreen,
  });

  final Widget initialScreen;

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.watch<AppSettingsProvider>();

    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'OVMS Connect',
      locale: settingsProvider.locale,
      debugShowCheckedModeBanner: false,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: settingsProvider.lightThemeData,
      darkTheme: settingsProvider.darkThemeData,
      themeMode: settingsProvider.themeMode,
      // Above the navigator, so the static palette is set before any screen
      // builds, also after an OS day/night switch. The image warmer needs the
      // app's image configuration.
      builder: (context, child) => AppPaletteScope(
        child: VehicleImageWarmer(child: child),
      ),
      home: initialScreen,
      routes: {
        '/settings': (context) => const SettingsScreen(),
        '/home': (context) => const HomeScreen(),
        '/commands': (context) => const CommandsScreen(),
        '/console': (context) => const ConsoleScreen(),
        '/map': (context) => const MapScreen(),
        '/notifications': (context) => const NotificationsScreen(),
      },
    );
  }
}
