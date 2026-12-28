import 'dart:collection';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:ovms_connect/core/models/log_entry.dart';
import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:ovms_connect/core/utils/metric_payload_parser.dart';
import 'package:ovms_connect/core/utils/mqtt_topic_matcher.dart';
import 'package:ovms_connect/core/utils/modem_pin.dart';
import 'package:ovms_connect/core/utils/notification_dedup.dart';
import '../ovms_data_provider_base.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

mixin MessageProcessingMixin on OvmsDataProviderBase {
  bool get isDiscoveringVehicles;
  Set<String> get discoveredVehicleIds;
  set lastDataUpdateTime(DateTime? value);

  NotificationService get notificationService;

  // Methods from TopicGenerationMixin
  String getBaseTopicPrefix();
  (String vehicleId, String relativeTopic)? widgetMetricTopicOwner(String topic);

  // Internal methods and getters for event log and notifications
  List<LogEntry> get eventLogList;
  void addToEventLog(LogEntry entry);
  void addNotificationToStream(OvmsNotification notification);

  /// From NotificationManagementMixin: runs [action] once the stored history
  /// has loaded.
  void afterHistoryLoad(void Function() action);

  // The topic prefixes of the ingest path, derived from the base prefix. The
  // base is memoized and changes instance only with its inputs, so its identity
  // is the cache key.
  String? _ingestBase;
  String _ingestResponsePrefix = '';
  String _ingestEventPrefix = '';
  String _ingestNotifyPrefix = '';

  void _refreshIngestPrefixes(String base) {
    if (identical(base, _ingestBase)) return;
    _ingestBase = base;
    _ingestResponsePrefix =
        base.isEmpty ? '' : '${base}client/$persistentClientId/response/';
    // Same as TopicGenerationMixin.getEventTopic.
    _ingestEventPrefix = base.isEmpty ? '' : '${base}event';
    _ingestNotifyPrefix = base.isEmpty ? '' : '${base}notify/';
  }

  /// Whether a parsed reading equals the stored one, in type as well: `80` and
  /// `80.0` are equal in Dart, but `getMetric<double>` returns null for an int.
  /// Lists are compared by content, since every payload parses to a new one.
  static bool _sameMetricValue(Object? previous, Object? value) {
    if (previous is List && value is List) return listEquals(previous, value);
    if (previous == null || previous.runtimeType != value.runtimeType) {
      return false;
    }
    return previous == value;
  }

  void processMessage(String topic, String payload) {
    if (isDiscoveringVehicles && ovmsUsername.isNotEmpty) {
      final discoveryTopicPattern = 'ovms/$ovmsUsername/+/metric/m/version';

      if (isTopicMatched(discoveryTopicPattern, topic)) {
        final parts = topic.split('/');
        if (parts.length >= 4) {
          final vehicleId = parts[2];
          appLog("Discovered vehicle ID via version: $vehicleId");
          discoveredVehicleIds.add(vehicleId);
        }
      }
    }

    lastDataUpdateTime = DateTime.now();
    _refreshIngestPrefixes(getBaseTopicPrefix());
    final clientResponsePrefix = _ingestResponsePrefix;
    final eventTopicPrefix = _ingestEventPrefix;
    final notifyBaseTopic = _ingestNotifyPrefix;

    if (notifyBaseTopic.isNotEmpty && topic.startsWith(notifyBaseTopic)) {
      final type = topic.substring(notifyBaseTopic.length).split('/').first;
      // 'data' carries raw history records (GPS track logs etc.) for the
      // server's services, 'stream' high-frequency live data; neither is a
      // user-facing notification. Same rule as the server's subscriber.
      if (type == 'data' || type == 'stream') {
        return;
      }
      final now = DateTime.now();
      // Only the active vehicle is subscribed, on every transport.
      final vehicleId = activeVehicle?.id;
      // Only after the stored history has loaded: the load replaces the list,
      // so an earlier entry would be lost, and a save before it would overwrite
      // the stored history. The duplicate check needs the loaded list too.
      afterHistoryLoad(() {
        // The server pushes the same event; the copy arriving second is
        // dropped. Compared masked, because stored texts are (the constructor
        // masks a SIM PIN).
        if (isDuplicateNotification(notifications, maskModemPin(payload), now,
            vehicleId: vehicleId)) {
          appLog('OvmsDataProvider: Ignoring MQTT notification already delivered as a push.');
          return;
        }
        final newNotification = OvmsNotification(
          id: uuid.v4(),
          timestamp: now,
          type: type.isNotEmpty ? type : "general",
          message: payload,
          fullTopic: topic,
          vehicleId: vehicleId,
        );
        if (!insertIntoHistory(newNotification)) return;
        unreadNotificationCount++;
        addNotificationToStream(newNotification);
        // Debounced: notifications arrive in bursts when a module drains its
        // backlog.
        scheduleNotificationsSave();
        notifyListenersCoalesced();
      });
      return;
    }

    if (eventTopicPrefix.isNotEmpty && topic.startsWith(eventTopicPrefix)) {
        String eventIdentifier;
        String displayMessage;

        if (topic.length > eventTopicPrefix.length && topic[eventTopicPrefix.length] == '/') {
            eventIdentifier = topic.substring(eventTopicPrefix.length + 1);
            if (payload.isNotEmpty && payload != "0") {
                displayMessage = "${eventIdentifier.replaceAll('/', '.')} ($payload)";
            } else {
                displayMessage = eventIdentifier.replaceAll('/', '.');
            }
        } else if (topic == eventTopicPrefix) {
            eventIdentifier = payload;
            displayMessage = payload;
        } else {
            final newEntry = LogEntry(message: payload, topic: topic);
            addToEventLog(newEntry);
            notifyListenersCoalesced();
            return;
        }

        String normalizedIdentifier = eventIdentifier.replaceAll('.', '/');

        if (eventLogList.isNotEmpty) {
            final lastEntry = eventLogList.first;
            final timeDiff = DateTime.now().difference(lastEntry.timestamp);

            String lastMessage = lastEntry.message;
            String lastBaseIdentifier;
            int parenIndex = lastMessage.indexOf(' (');
            if (parenIndex != -1 && lastMessage.endsWith(')')) {
                lastBaseIdentifier = lastMessage.substring(0, parenIndex);
            } else {
                lastBaseIdentifier = lastMessage;
            }

            String lastNormalizedIdentifier = lastBaseIdentifier.replaceAll('.', '/');

            if (lastNormalizedIdentifier == normalizedIdentifier && timeDiff < const Duration(milliseconds: 750)) {
                appLog("Deduplicating event: current_norm_id='$normalizedIdentifier' vs last_norm_id='$lastNormalizedIdentifier'");
                return;
            }
        }

        final newEntry = LogEntry(message: displayMessage, topic: topic);
        addToEventLog(newEntry);
        notifyListenersCoalesced();
        return;
    }

    if (clientResponsePrefix.isNotEmpty && topic.startsWith(clientResponsePrefix)) {
      final requestId = topic.substring(clientResponsePrefix.length);
      if (activeCommandRequests.containsKey(requestId)) {
        consoleResponseController.add(<String, String>{
          'requestId': requestId,
          'command': activeCommandRequests[requestId] ?? 'Unknown Command',
          'response': payload,
        });
        activeCommandRequests.remove(requestId);
      } else {
         appLog("OvmsDataProvider: Received a response for an unknown/expired per-command request ID '$requestId'");
      }
      return;
    }

    final metricPrefix = getMetricTopicPrefix();
    if (metricPrefix.isEmpty || !topic.startsWith(metricPrefix)) {
      // A widget metric of *another* saved vehicle goes straight to the
      // widgets, never into `metrics`, which belongs to the active vehicle and
      // is cached under its id.
      final owner = widgetMetricTopicOwner(topic);
      if (owner != null) {
        notificationService.widgetService.ingestOtherVehicleMetric(
          vehicleId: owner.$1,
          relativeTopic: owner.$2,
          payload: payload,
        );
      }
      return;
    }

    final String relativeTopicForCheck = topic.substring(metricPrefix.length);

    final value = parseMetricPayload(relativeTopicForCheck, payload);
    if (_sameMetricValue(metrics[topic], value)) {
      // An unchanged reading moves neither the revision (which the periodic
      // cache save checks) nor the listeners. The widgets still hear of it, for
      // their "last update"; their service drops writes that change nothing.
      _checkAndTriggerWidgetUpdate(relativeTopicForCheck);
      return;
    }
    metrics[topic] = value;
    bumpMetricsRevision();

    // The vehicle-specific metrics screen has no topic list and subscribes to a
    // revision: [OvmsDataProviderBase.vehicleSpecificMetricsRevision].
    if (relativeTopicForCheck.startsWith('x')) {
      bumpVehicleSpecificMetricsRevision();
    }

    _checkAndTriggerWidgetUpdate(relativeTopicForCheck);

    // Coalesced: a streaming module sends these faster than the UI can repaint.
    notifyListenersCoalesced();
  }

  /// Triggers a widget update if the metric is one the widgets draw. Non-active
  /// vehicles are subscribed to the same list.
  void _checkAndTriggerWidgetUpdate(String relativeTopic) {
    if (WidgetService.metricTopics.contains(relativeTopic)) {
      _scheduleWidgetUpdate();
    }
  }

  /// Hands the reading to the widgets, rate limited by [WidgetService]. Also in
  /// the background, only less often: the home screen should show the last
  /// reading that arrived.
  void _scheduleWidgetUpdate() {
    notificationService.widgetService.updateWidgetFromMetrics(
      metrics,
      getMetricTopicPrefix(),
      activeVehicle?.id,
      minimumInterval: isAppInBackground
          ? WidgetService.backgroundInterval
          : WidgetService.foregroundInterval,
    );
  }

  /// Value of [relativeTopic] for the active vehicle, or `null` when the metric
  /// has never arrived, no vehicle is selected, or the stored value is not a [T].
  ///
  /// A module may send the literal payload `N/A`, which arrives as the String
  /// `'N/A'`; callers that display raw values must check for it.
  T? getMetric<T>(String relativeTopic) {
    final prefix = getMetricTopicPrefix();
    if (prefix.isEmpty) return null;
    final value = metrics['$prefix$relativeTopic'];
    return value is T ? value : null;
  }

  List<String> getListMetricAsString(String relativeTopic, {List<String> defaultValue = const []}) {
    final dynamic value = getMetric(relativeTopic);

    if (value == null || value == 'N/A') {
        return defaultValue;
    }

    if (value is List) {
        if (value.isEmpty) return defaultValue;
        return value.map((e) => e.toString().trim()).toList();
    } else if (value is String) {
        if (value.trim().isEmpty) return defaultValue;
        if (value.contains(';')) {
            return value.split(';').map((e) => e.trim()).toList();
        } else if (value.contains(',')) {
             return value.split(',').map((e) => e.trim()).toList();
        }
        else {
            return [value.trim()];
        }
    }
    return defaultValue;
  }
  
  bool isMetricValidAndNotEmpty(String relativeTopic) {
    final prefix = getMetricTopicPrefix();
    if (prefix.isEmpty) return false;
    final fullTopicPath = '$prefix$relativeTopic';

    if (!metrics.containsKey(fullTopicPath)) {
      return false;
    }

    dynamic value = metrics[fullTopicPath];

    if (value == null) return false;
    if (value is String) {
      final trimmedValue = value.trim();
      return trimmedValue.isNotEmpty && trimmedValue.toLowerCase() != 'n/a';
    }
    if (value is List) {
      if (value.isEmpty) return false;
      return value.any((element) {
        if (element == null) return false;
        if (element is String) {
          final trimmed = element.trim();
          return trimmed.isNotEmpty && trimmed.toLowerCase() != 'n/a';
        }
        return true;
      });
    }
    return true;
  }
  
  Map<String, dynamic> getAllMetricsData() {
    final Map<String, dynamic> result = {};
    final String prefix = getMetricTopicPrefix();
    if (prefix.isEmpty) return result;
    metrics.forEach((fullTopic, value) {
      if (fullTopic.startsWith(prefix)) {
        result[fullTopic.substring(prefix.length)] = value;
      }
    });
    return result;
  }

  Map<String, dynamic> getVehicleSpecificMetricsData() {
    final Map<String, dynamic> vehicleSpecificMetrics = LinkedHashMap<String, dynamic>(
      equals: (a, b) => a.toLowerCase() == b.toLowerCase(),
      hashCode: (key) => key.toLowerCase().hashCode,
    );
    final String metricPathPrefix = getMetricTopicPrefix();

    if (metricPathPrefix.isEmpty) {
      return vehicleSpecificMetrics;
    }

    metrics.forEach((fullTopic, value) {
      if (fullTopic.startsWith(metricPathPrefix)) {
        String relativeTopic = fullTopic.substring(metricPathPrefix.length);
        if (relativeTopic.startsWith('x')) {
          if (relativeTopic.length > 1 && (relativeTopic.contains('/') || relativeTopic.contains('.'))) {
            vehicleSpecificMetrics[relativeTopic] = value;
          }
        }
      }
    });
    return vehicleSpecificMetrics;
  }
}