import 'package:unifiedpush_platform_interface/data/failed_reason.dart';
import 'package:unifiedpush_platform_interface/data/push_endpoint.dart';
import 'package:unifiedpush_platform_interface/data/push_message.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';

export 'package:unifiedpush_platform_interface/data/failed_reason.dart';
export 'package:unifiedpush_platform_interface/data/push_endpoint.dart';
export 'package:unifiedpush_platform_interface/data/push_message.dart';

/// The argument `main` gets when the UnifiedPush receiver starts an engine for
/// a push that no other engine will collect: `unifiedpush_android` for a fresh
/// process, `OvmsUnifiedPushService` on every event while no activity engine
/// is attached.
///
/// That engine runs the default entrypoint without an activity or lifecycle
/// events, so `main` must check for this: the full app would take itself for
/// the foreground and connect MQTT.
const String kUnifiedPushBackgroundArg = '--unifiedpush-bg';

/// The slice of the `unifiedpush` umbrella package that this app uses: thin
/// forwarders to [UnifiedPushPlatform.instance].
///
/// Not the umbrella itself: it always depends on `unifiedpush_linux`, which
/// pulls in `webcrypto`. That builds BoringSSL into every mobile build and
/// applies the Kotlin Gradle Plugin, which blocks `android.builtInKotlin=true`
/// under AGP 9. Android only; call sites check `Platform.isAndroid`.
class UnifiedPush {
  /// Registers the event listeners. Returns whether a distributor is saved.
  ///
  /// [onCollecting] runs as soon as this engine collects push events, before
  /// the later steps, which may still throw.
  static Future<bool> initialize({
    void Function(PushEndpoint endpoint, String instance)? onNewEndpoint,
    void Function(FailedReason reason, String instance)? onRegistrationFailed,
    void Function(String instance)? onUnregistered,
    void Function(PushMessage message, String instance)? onMessage,
    void Function(String instance)? onTempUnavailable,
    void Function()? onCollecting,
  }) async {
    await UnifiedPushPlatform.instance.initializeCallback(
      onNewEndpoint: (PushEndpoint e, String i) async => onNewEndpoint?.call(e, i),
      onRegistrationFailed: (FailedReason r, String i) async => onRegistrationFailed?.call(r, i),
      onUnregistered: (String i) async => onUnregistered?.call(i),
      onMessage: (PushMessage m, String i) async => onMessage?.call(m, i),
    );
    onCollecting?.call();
    await UnifiedPushPlatform.instance
        .initializeOnTempUnavailable((String i) async => onTempUnavailable?.call(i));
    return await getDistributor() != null;
  }

  /// Registers the app to the saved distributor under [instance].
  static Future<void> register({
    required String instance,
    List<String>? features = const [],
    String? messageForDistributor,
    String? vapid,
  }) async {
    await UnifiedPushPlatform.instance
        .register(instance, features ?? [], messageForDistributor, vapid);
  }

  /// Gives up the registration held under [instance].
  static Future<void> unregister(String instance) =>
      UnifiedPushPlatform.instance.unregister(instance);

  /// Uses the saved distributor, else the system default. Returns whether one
  /// could be selected.
  static Future<bool> tryUseCurrentOrDefaultDistributor() =>
      UnifiedPushPlatform.instance.tryUseCurrentOrDefaultDistributor();

  /// The qualified identifier of the distributor in use.
  static Future<String?> getDistributor() =>
      UnifiedPushPlatform.instance.getDistributor();
}
