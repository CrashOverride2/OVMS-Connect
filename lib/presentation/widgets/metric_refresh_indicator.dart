import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';

/// A [RefreshIndicator] that is only there on a transport that can honour it.
/// The direct WiFi link and V2 cannot ask the module to resend
/// ([OvmsDataProviderBase.supportsMetricRefresh]).
class MetricRefreshIndicator extends StatelessWidget {
  const MetricRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.notificationPredicate = defaultScrollNotificationPredicate,
  });

  final Future<void> Function() onRefresh;
  final Widget child;

  /// As [RefreshIndicator.notificationPredicate]. A screen that must not be
  /// pulled at times answers false instead of removing the indicator, which
  /// would rebuild everything under it.
  final ScrollNotificationPredicate notificationPredicate;

  @override
  Widget build(BuildContext context) {
    final supported = context
        .select<OvmsDataProvider, bool>((p) => p.supportsMetricRefresh);
    if (!supported) return child;
    return RefreshIndicator(
      onRefresh: onRefresh,
      notificationPredicate: notificationPredicate,
      child: child,
    );
  }
}
