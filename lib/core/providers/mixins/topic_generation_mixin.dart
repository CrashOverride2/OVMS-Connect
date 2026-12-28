import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/services/widget_service.dart';

import '../ovms_data_provider_base.dart';

mixin TopicGenerationMixin on OvmsDataProviderBase {

  // Memo of the last computed prefixes and their inputs. `getMetricTopicPrefix`
  // runs on every `getMetric` call, while the inputs change only on a vehicle
  // or transport switch.
  String? _basePrefixMemo;
  String _memoUsername = '';
  String? _memoVehicleId;
  String? _memoCustomTopicPath;
  bool _memoDirectMode = false;
  bool _memoV2Mode = false;

  String? _metricPrefixMemo;
  String? _metricPrefixMemoBase;

  String getBaseTopicPrefix() {
    final vehicle = activeVehicle;
    final vehicleId = vehicle?.id;
    final customTopicPath = vehicle?.customTopicPath;

    final memo = _basePrefixMemo;
    if (memo != null &&
        _memoUsername == ovmsUsername &&
        _memoVehicleId == vehicleId &&
        _memoCustomTopicPath == customTopicPath &&
        _memoDirectMode == isDirectMode &&
        _memoV2Mode == isV2Mode) {
      return memo;
    }

    final computed = _computeBaseTopicPrefix(vehicle, customTopicPath);
    _basePrefixMemo = computed;
    _memoUsername = ovmsUsername;
    _memoVehicleId = vehicleId;
    _memoCustomTopicPath = customTopicPath;
    _memoDirectMode = isDirectMode;
    _memoV2Mode = isV2Mode;
    return computed;
  }

  String _computeBaseTopicPrefix(Vehicle? vehicle, String? customTopicPath) {
    if (vehicle == null) return '';

    // V2 has no topic namespace; this prefix is an internal routing and cache
    // key. It must differ from the MQTT one: the transports carry different
    // subsets of the metrics, and a shared cache entry would hand V2 readings
    // it can never refresh.
    if (isV2Mode) return 'ovms/v2/${vehicle.id}/';

    if (customTopicPath != null && customTopicPath.isNotEmpty) {
      return customTopicPath.endsWith('/')
          ? customTopicPath
          : '$customTopicPath/';
    }

    if (ovmsUsername.isEmpty) {
      // Direct mode needs a non-empty prefix even without a cloud account, or
      // processMessage drops every translated frame.
      return isDirectMode ? 'ovms/direct/${vehicle.id}/' : '';
    }
    return 'ovms/$ovmsUsername/${vehicle.id}/';
  }

  @override
  String getMetricTopicPrefix() {
    final base = getBaseTopicPrefix();
    // The base is the memoized instance, so identity is a valid cache key.
    if (identical(base, _metricPrefixMemoBase)) return _metricPrefixMemo!;
    final computed = base.isEmpty ? '' : '${base}metric/';
    _metricPrefixMemoBase = base;
    _metricPrefixMemo = computed;
    return computed;
  }

  String getEventTopic() {
    final base = getBaseTopicPrefix();
    return base.isEmpty ? '' : '${base}event';
  }

  String getEventWildcardTopic() {
    final base = getBaseTopicPrefix();
    return base.isEmpty ? '' : '${base}event/#';
  }

  String getNotifyWildcardTopic() {
    final base = getBaseTopicPrefix();
    return base.isEmpty ? '' : '${base}notify/#';
  }

  String getRequestTopicPrefix() {
    final base = getBaseTopicPrefix();
    if (base.isEmpty) return '';
    return '${base}client/$persistentClientId/request/';
  }

  String getCommandTopicPrefix() {
    final base = getBaseTopicPrefix();
    if (base.isEmpty) return '';
    return '${base}client/$persistentClientId/command/';
  }

  List<String> generateFullTopicList() {
    final metricPrefix = getMetricTopicPrefix();
    final basePrefix = getBaseTopicPrefix();
    final eventWildcard = getEventWildcardTopic();
    final notifyWildcard = getNotifyWildcardTopic();
    List<String> topics = [];

    if (metricPrefix.isNotEmpty) {
      topics.add('$metricPrefix#');
    }
    if (basePrefix.isNotEmpty) {
      topics.add('${basePrefix}client/$persistentClientId/response/+');
    }
    if (eventWildcard.isNotEmpty) {
      topics.add(eventWildcard);
    }
    if (notifyWildcard.isNotEmpty) {
      topics.add(notifyWildcard);
    }
    topics.addAll(generateWidgetMetricTopics());
    return topics;
  }

  /// Metric prefix of any saved vehicle, active or not. Always the plain cloud
  /// form: only the topic path differs per vehicle, and discovery and direct
  /// mode are states of *this* connection.
  String _cloudMetricPrefixFor(Vehicle vehicle) {
    final custom = vehicle.customTopicPath;
    if (custom != null && custom.isNotEmpty) {
      return custom.endsWith('/') ? '${custom}metric/' : '$custom/metric/';
    }
    if (ovmsUsername.isEmpty) return '';
    return 'ovms/$ovmsUsername/${vehicle.id}/metric/';
  }

  /// Vehicle id by metric prefix, for the widget metrics of non-active
  /// vehicles. Rebuilt with the subscription, so it only names subscribed
  /// topics.
  final Map<String, String> _widgetMetricPrefixes = {};

  /// The widget metrics of every *other* saved vehicle; without them a widget
  /// for another car has no source on a plain broker. Named topics, not
  /// `metric/#`, which would pull that car's entire metric stream.
  List<String> generateWidgetMetricTopics() {
    _widgetMetricPrefixes.clear();
    if (isDirectMode || isV2Mode) return const [];

    final activeId = activeVehicle?.id;
    final topics = <String>[];
    for (final vehicle in savedVehicles) {
      if (vehicle.id == activeId) continue;
      final prefix = _cloudMetricPrefixFor(vehicle);
      // Two vehicles on one topic path are ambiguous: the first one wins.
      if (prefix.isEmpty || _widgetMetricPrefixes.containsKey(prefix)) continue;
      _widgetMetricPrefixes[prefix] = vehicle.id;
      for (final metric in WidgetService.otherVehicleTopics) {
        topics.add('$prefix$metric');
      }
    }
    return topics;
  }

  /// The vehicle and metric name of a widget metric topic, or null when [topic]
  /// is not one of [generateWidgetMetricTopics].
  (String vehicleId, String relativeTopic)? widgetMetricTopicOwner(String topic) {
    for (final entry in _widgetMetricPrefixes.entries) {
      if (topic.startsWith(entry.key)) {
        // Deleted since it was subscribed: its readings arrive until the next
        // connect and must not write its widget data anew.
        if (!savedVehicles.any((v) => v.id == entry.value)) return null;
        return (entry.value, topic.substring(entry.key.length));
      }
    }
    return null;
  }
}