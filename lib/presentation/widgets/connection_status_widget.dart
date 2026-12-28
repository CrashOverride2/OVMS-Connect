import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/utils/formatters.dart';
import 'package:ovms_connect/core/utils/module_data_freshness.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class ConnectionStatusWidget extends StatefulWidget {
  const ConnectionStatusWidget({
    super.key,
    this.compact = false,
    this.onDirectConnect,
    this.directConnectKey,
  });

  /// Drawn inside the tablet's floating chrome row: no tinted background and no
  /// vertical padding. The error banner still follows underneath and must not
  /// be dropped.
  final bool compact;

  /// Opens the direct WiFi link; null (vehicle has none) hides the button. Not
  /// drawn while the link is up, when "back to cloud" takes its place.
  final VoidCallback? onDirectConnect;

  /// Anchor of the WiFi button for the home shell's hint.
  final GlobalKey? directConnectKey;

  @override
  State<ConnectionStatusWidget> createState() => _ConnectionStatusWidgetState();
}

class _ConnectionStatusWidgetState extends State<ConnectionStatusWidget> {
  /// Rebuilds periodically: the data age is computed in [build], and a car that
  /// has gone quiet triggers no rebuild, so the verdict would freeze.
  Timer? _ageTicker;

  bool get compact => widget.compact;

  @override
  void initState() {
    super.initState();
    _ageTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ageTicker?.cancel();
    super.dispose();
  }

  int _getLteBars(dynamic dbmValue) {
    if (dbmValue == null || dbmValue == 'N/A') return 0;
    double dbm;
    if (dbmValue is String) {
      dbm = double.tryParse(dbmValue) ?? -200;
    } else if (dbmValue is num) {
      dbm = dbmValue.toDouble();
    } else {
      return 0;
    }

    if (dbm >= -90) return 4;
    if (dbm >= -98) return 3;
    if (dbm >= -105) return 2;
    if (dbm >= -115) return 1;
    return 0;
  }

  int _getGpsBars(dynamic percentValue) {
    if (percentValue == null || percentValue == 'N/A') return 0;
    double percent;
    if (percentValue is String) {
      percent = double.tryParse(percentValue) ?? 0;
    } else if (percentValue is num) {
      percent = percentValue.toDouble();
    } else {
      return 0;
    }

    if (percent >= 80) return 4;
    if (percent >= 60) return 3;
    if (percent >= 40) return 2;
    if (percent >= 20) return 1;
    return 0;
  }

  Widget _buildSignalBars(int barCount, Color barColor,
      {bool isGps = false,
      double iconSizeFactor = 1.0,
      String semanticsPrefix = ''}) {
    List<Widget> bars = [];
    final double barBaseHeight = 6 * iconSizeFactor;
    final double barWidth = 2.5 * iconSizeFactor;
    final double barSpacing = 1 * iconSizeFactor;
    final double borderRadius = 1.0 * iconSizeFactor;

    for (int i = 0; i < 4; i++) {
      bars.add(
        Container(
          margin: EdgeInsets.only(right: barSpacing),
          width: barWidth,
          height: barBaseHeight + (i * 2 * iconSizeFactor),
          decoration: BoxDecoration(
            color: i < barCount ? barColor : barColor.withValues(alpha:0.25),
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        ),
      );
    }
    // The bars say nothing to a screen reader: announced as "<LTE|GPS> <n>/4".
    return Semantics(
      label: '$semanticsPrefix $barCount/4',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: bars,
      ),
    );
  }

  /// Reads a whole-number metric whatever shape the payload parser left it in.
  static int? _asInt(dynamic raw) {
    if (raw == null || raw == 'N/A') return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString().trim());
  }

  /// Metrics this line renders; connection state comes from [_connectionState].
  static const List<String> _metricTopics = [
    constants.topicTimeUtc,
    // Not rendered: these set the module's current publishing interval, which
    // its silence is judged against.
    constants.topicVEOn,
    constants.topicVCCharging,
    constants.topicVEAwake,
    constants.topicSV3Peers,
    constants.topicNetMdmSq,
    constants.topicVPGpsSq,
    constants.topicVPGpsLock,
    constants.topicVEAux12v,
    constants.topicVB12vVoltage,
    constants.topicVECharging12v,
  ];

  /// The connection facts [BuildContext.watchMetrics] does not cover, as a
  /// record so the selector compares field by field.
  ///
  /// The last two (freshness clock, car online) are V2 only and null on other
  /// transports, where `lastDataUpdateTime` moves with every MQTT message and
  /// would rebuild this always-visible widget each time.
  static (int, String?, MqttErrorKind?, bool, DateTime?, bool?)
      _connectionState(OvmsDataProvider p) => (
            p.autoReconnectAttempts,
            p.lastConnectionError,
            p.lastConnectionErrorKind,
            p.isManuallyDisconnected,
            p.v2ModuleDataAsOf,
            p.v2CarOnline,
          );

  @override
  Widget build(BuildContext context) {
    // Not the whole provider: this widget sits above every screen.
    final ovmsProvider = context.watchMetrics(_metricTopics);
    final (
      autoReconnectAttempts,
      lastConnectionError,
      connectionErrorKind,
      isManuallyDisconnected,
      v2ModuleDataAsOf,
      v2CarOnline,
    ) = context.select<OvmsDataProvider,
        (int, String?, MqttErrorKind?, bool, DateTime?, bool?)>(
        _connectionState);
    final l10n = AppLocalizations.of(context)!;
    final connectionStatus = ovmsProvider.connectionStatus;
    final localizedConnectionError =
        formatConnectionError(l10n, connectionErrorKind);
    final theme = Theme.of(context);
    final Color defaultIconAndTextColor = theme.textTheme.bodySmall?.color ?? AppColors.textTertiary;

    IconData connIcon;
    Color connColor;
    String connText;
    bool moduleDataStale = false;
    String staleDataMessage = l10n.widget_connection_moduleStatus;
    // V2 only, appended to the state line; see below.
    String dataAgeSuffix = '';

    final moduleUtcTimeRaw = ovmsProvider.getMetric(constants.topicTimeUtc);
    final DateTime? moduleUtcDateTime = parseModuleUtc(moduleUtcTimeRaw);

    // Only meaningful with a live session; otherwise the switch below says
    // "offline".
    final bool sessionLive = connectionStatus == OvmsMqttState.connected ||
        connectionStatus == OvmsMqttState.switchingVehicle ||
        connectionStatus == OvmsMqttState.backgrounded;

    if (sessionLive) {
      final peers = _asInt(ovmsProvider.getMetric(constants.topicSV3Peers));
      // V2 carries no module clock: judged by when the car last transmitted
      // and whether the server calls it online.
      final moduleData = ovmsProvider.isV2Mode
          ? evaluateV2ModuleData(
              moduleDataAsOf: v2ModuleDataAsOf?.toUtc(),
              nowUtc: DateTime.now().toUtc(),
              carOnline: v2CarOnline,
            )
          : evaluateModuleData(
            moduleUtc: moduleUtcDateTime,
            timestampReported: moduleUtcTimeRaw != null &&
                moduleUtcTimeRaw != 'N/A' &&
                !(moduleUtcTimeRaw is String && moduleUtcTimeRaw.isEmpty),
            nowUtc: DateTime.now().toUtc(),
            hasLiveTraffic: ovmsProvider.hasLiveModuleTraffic,
            carOn: ovmsProvider.getMetric<bool>(constants.topicVEOn) ?? false,
            charging:
                ovmsProvider.getMetric<bool>(constants.topicVCCharging) ?? false,
            // The module counts a peer for 120 s after each
            // `client/<id>/active`. Our own ping counts too: the metric is
            // only republished on change and can still read 0 right after
            // connecting.
            hasPeers: (peers != null && peers > 0) ||
                (connectionStatus == OvmsMqttState.connected &&
                    !ovmsProvider.isAppInBackground),
            awake: ovmsProvider.getMetric<bool>(constants.topicVEAwake) ?? false,
          );

      moduleDataStale = moduleData.isStale;

      // V2 replays its stored burst (dated with `T`) at every login, so the
      // readings can be far older than the connection. The age is named until
      // the car's own transmissions take over.
      final dataAge = moduleData.age;
      if (ovmsProvider.isV2Mode &&
          dataAge != null &&
          dataAge >= kDataAgeDisplayFloor) {
        dataAgeSuffix = ' (${formatDataAge(l10n, dataAge)})';
      }

      staleDataMessage = switch (moduleData.freshness) {
        ModuleDataFreshness.fresh => staleDataMessage,
        ModuleDataFreshness.stale => l10n.widget_connection_staleData,
        ModuleDataFreshness.clockInvalid => l10n.widget_connection_timeSyncIssue,
        ModuleDataFreshness.noTimestamp => l10n.widget_connection_moduleStatus,
        // V2 only: names the cause, where "stale data" names the symptom.
        ModuleDataFreshness.vehicleOffline =>
          l10n.widget_connection_vehicleOffline,
      };
    }

    final bool isDirectMode = ovmsProvider.isDirectMode;

    switch (connectionStatus) {
      case OvmsMqttState.connected:
      case OvmsMqttState.switchingVehicle:
      case OvmsMqttState.backgrounded:
        connIcon = moduleDataStale
            ? Icons.sync_problem_outlined
            : (isDirectMode ? Icons.wifi : Icons.cloud_done_outlined);
        connColor = moduleDataStale ? AppColors.warning : AppColors.success;
        connText = (moduleDataStale
                ? staleDataMessage
                : (isDirectMode
                    ? l10n.directConnection_statusLabel
                    : l10n.widget_connection_connected)) +
            dataAgeSuffix;
        break;
      case OvmsMqttState.connecting:
      case OvmsMqttState.reconnecting:
        connIcon = isDirectMode ? Icons.wifi_find_outlined : Icons.cloud_upload_outlined;
        connColor = AppColors.warning;
        connText = autoReconnectAttempts > 0 && !isDirectMode
            ? l10n.widget_connection_reconnecting(autoReconnectAttempts)
            : l10n.widget_connection_connecting;
        break;
      case OvmsMqttState.error:
        connIcon = Icons.error_outline;
        connColor = AppColors.danger;
        connText = l10n.widget_connection_fault;
        break;
      case OvmsMqttState.disconnected:
        connIcon = Icons.cloud_off_outlined;
        connColor = AppColors.danger;
        moduleDataStale = true;
        staleDataMessage = l10n.widget_connection_offline;
        connText = isManuallyDisconnected ? l10n.widget_connection_disconnected : staleDataMessage;
        break;
    }

    final modemSq = ovmsProvider.getMetric(constants.topicNetMdmSq);
    final gpsSq = ovmsProvider.getMetric(constants.topicVPGpsSq);
    final gpsLock = ovmsProvider.getMetric<bool>(constants.topicVPGpsLock) ?? false;

    final isCanActive = ovmsProvider.getMetric<bool>(constants.topicVEAux12v) ?? false;
    final voltage12VRaw = ovmsProvider.getMetric(constants.topicVB12vVoltage);
    final isCharging12V = ovmsProvider.getMetric<bool>(constants.topicVECharging12v) ?? false;

    String voltage12VDisplay = "N/A V";
    double? voltage12VNum;

    if (voltage12VRaw != null && voltage12VRaw != 'N/A') {
      if (voltage12VRaw is String) {
        voltage12VNum = double.tryParse(voltage12VRaw);
      } else if (voltage12VRaw is num) {
        voltage12VNum = voltage12VRaw.toDouble();
      }
      if (voltage12VNum != null) {
        voltage12VDisplay = "${voltage12VNum.toStringAsFixed(1)}V";
      }
    }

    Color battery12VColor = defaultIconAndTextColor;
    if (isCharging12V) {
      battery12VColor = AppColors.info;
    } else if (voltage12VNum != null) {
      if (voltage12VNum < 12.0) {
        battery12VColor = AppColors.danger;
      } else {
        battery12VColor = AppColors.success;
      }
    }

    int lteBars = _getLteBars(modemSq);
    int gpsSignalBars = gpsLock ? _getGpsBars(gpsSq) : 0;

    const double topIconSize = 13.0;
    final Color signalLabelColor = connColor.withValues(alpha:0.9);

    final bool showErrorBanner = lastConnectionError != null &&
        (connectionStatus == OvmsMqttState.connecting ||
         connectionStatus == OvmsMqttState.reconnecting ||
         connectionStatus == OvmsMqttState.disconnected ||
         connectionStatus == OvmsMqttState.error);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 4.0)
              // The 22 dp button is the tallest child; 2 dp around it suffice.
              : const EdgeInsets.symmetric(horizontal: 12.0, vertical: 2.0),
          // Same height with or without a WiFi button, and as the home shell's
          // "connecting" line.
          constraints: compact ? null : const BoxConstraints(minHeight: 26),
          color: compact
              ? null
              : theme.colorScheme.surface.withValues(alpha: 0.05),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(l10n.widget_connection_lte, style: theme.textTheme.labelSmall?.copyWith(color: signalLabelColor, fontSize: 9.5, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 2),
                  _buildSignalBars(lteBars, connColor,
                      iconSizeFactor: 0.85,
                      semanticsPrefix: l10n.widget_connection_lte),
                  const SizedBox(width: 8),
                  Text(l10n.widget_connection_gps, style: theme.textTheme.labelSmall?.copyWith(color: signalLabelColor, fontSize: 9.5, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 2),
                  _buildSignalBars(gpsSignalBars, connColor,
                      isGps: true,
                      iconSizeFactor: 0.85,
                      semanticsPrefix: l10n.widget_connection_gps),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(connIcon,
                      color: connColor, size: topIconSize + (moduleDataStale && connectionStatus == OvmsMqttState.connected ? 2.5 : 1.5)),
                  const SizedBox(width: 5),
                  Text(connText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: connColor,
                        fontWeight: FontWeight.bold,
                        fontSize: moduleDataStale && connectionStatus == OvmsMqttState.connected ? 10.0 : 11.0,
                        letterSpacing: 0.5,
                      )),
                  if (isDirectMode)
                    Padding(
                      padding: const EdgeInsets.only(left: 8.0),
                      child: SizedBox(
                        height: 22,
                        child: OutlinedButton(
                          onPressed: () => ovmsProvider.exitDirectMode(),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.info,
                              side: BorderSide(color: AppColors.info.withValues(alpha:0.7)),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          child: Text(l10n.directConnection_backToCloudButton),
                        ),
                      ),
                    )
                  else if (widget.onDirectConnect != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 6.0),
                      child: SizedBox(
                        key: widget.directConnectKey,
                        width: 28,
                        height: 22,
                        child: IconButton(
                          onPressed: widget.onDirectConnect,
                          tooltip: l10n.directConnection_menuItem,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          iconSize: 16,
                          color: AppColors.info,
                          icon: const Icon(Icons.wifi),
                        ),
                      ),
                    ),
                  if (!isDirectMode && isManuallyDisconnected)
                    Padding(
                      padding: const EdgeInsets.only(left: 8.0),
                      child: SizedBox(
                        height: 22,
                        child: OutlinedButton(
                          onPressed: () => ovmsProvider.reconnect(),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.info,
                              side: BorderSide(color: AppColors.info.withValues(alpha:0.7)),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                          child: Text(l10n.widget_connection_reconnect),
                        ),
                      ),
                    )
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    l10n.widget_connection_can,
                    style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                        fontWeight: isCanActive ? FontWeight.bold : FontWeight.normal,
                        color: isCanActive ? AppColors.accentHighlight : defaultIconAndTextColor.withValues(alpha:0.6)),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.battery_std_outlined, size: topIconSize + 1, color: battery12VColor),
                  const SizedBox(width: 3),
                  Text(
                    voltage12VDisplay,
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 9.5, color: battery12VColor, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (showErrorBanner)
          GestureDetector(
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: Row(
                    children: [
                      Icon(Icons.error_outline, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Text(l10n.widget_connection_connectionError),
                    ],
                  ),
                  // Localized cause first, then the raw technical text in
                  // English, to match against the log in a bug report.
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(localizedConnectionError),
                      const SizedBox(height: 12),
                      Text(
                        l10n.widget_connection_technicalDetails,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.textTheme.bodySmall?.color
                              ?.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        lastConnectionError,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.widget_connection_close),
                    ),
                  ],
                ),
              );
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha:0.15),
                border: Border(
                  bottom: BorderSide(color: AppColors.danger.withValues(alpha:0.4), width: 2),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      localizedConnectionError,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.danger,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.info_outline, size: 14, color: AppColors.danger.withValues(alpha:0.8)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}