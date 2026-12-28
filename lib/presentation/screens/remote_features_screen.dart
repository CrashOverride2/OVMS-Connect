import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/presentation/screens/detail_info/system_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/battery_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/charging_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_status_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/network_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/location_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_specific_metrics_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/battery_12v_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/inverter_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/generator_info_screen.dart';
import 'package:ovms_connect/presentation/screens/more_views.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/services/server_profile.dart';

class RemoteFeaturesScreen extends StatefulWidget {
  final bool isTabletView;
  final Function(Widget screen, String title)? onFeatureSelected;

  /// The search field's key for the home shell's one-off hint, which is drawn
  /// over the shell.
  final GlobalKey? hintSearchKey;

  /// The timeline entry's key, for the shell's hint that announces it.
  final GlobalKey? hintTimelineKey;

  const RemoteFeaturesScreen({
    super.key,
    this.isTabletView = false,
    this.onFeatureSelected,
    this.hintSearchKey,
    this.hintTimelineKey,
  });

  @override
  State<RemoteFeaturesScreen> createState() => _RemoteFeaturesScreenState();
}

class _RemoteFeaturesScreenState extends State<RemoteFeaturesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // The entries depend on the server type, which can change while this screen
    // is alive. Listen to `kind`, not `isPyovms`: a switch between a plain
    // broker and V2 leaves `isPyovms` false, and the list would keep offering
    // the configuration editor that corrupts values on V2.
    ServerProfile.kind.addListener(_onServerProfileChanged);
  }

  void _onServerProfileChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ServerProfile.kind.removeListener(_onServerProfileChanged);
    _searchController.dispose();
    super.dispose();
  }

  // Relative topic keys (slash notation) to localized display names.
  Map<String, String> _buildDisplayNames(AppLocalizations l10n) {
    return {
      'v/b/soc': l10n.topicDisplayName_v_b_soc,
      'v/b/range/est': l10n.topicDisplayName_v_b_range_est,
      'v/c/duration/full': l10n.topicDisplayName_v_c_duration_full,
      'v/c/duration/soc': l10n.topicDisplayName_v_c_duration_soc,
      'v/e/locked': l10n.topicDisplayName_v_e_locked,
      'v/c/charging': l10n.topicDisplayName_v_c_charging,
      'v/c/power': l10n.topicDisplayName_v_c_power,
      'v/c/mode': l10n.topicDisplayName_v_c_mode,
      'v/b/12v/voltage': l10n.topicDisplayName_v_b_12v_voltage,
      'v/b/12v/voltage/alert': l10n.topicDisplayName_v_b_12v_voltage_alert,
      'v/c/12v/temp': l10n.topicDisplayName_v_c_12v_temp,
      'v/c/state': l10n.topicDisplayName_v_c_state,
      'm/net/connected': l10n.topicDisplayName_m_net_connected,
      'm/net/type': l10n.topicDisplayName_m_net_type,
      'm/net/provider': l10n.topicDisplayName_m_net_provider,
      'm/net/sq': l10n.topicDisplayName_m_net_sq,
      'm/time/utc': l10n.topicDisplayName_m_time_utc,
      'm/version': l10n.topicDisplayName_m_version,
      'm/hardware': l10n.topicDisplayName_m_hardware,
      'v/p/gpslock': l10n.topicDisplayName_v_p_gpslock,
      'v/p/latitude': l10n.topicDisplayName_v_p_latitude,
      'v/p/longitude': l10n.topicDisplayName_v_p_longitude,
      'v/p/odometer': l10n.topicDisplayName_v_p_odometer,
      'v/e/on': l10n.topicDisplayName_v_e_on,
      'v/e/temp': l10n.topicDisplayName_v_e_temp,
      'v/e/aux12v': l10n.topicDisplayName_v_e_aux12v,
      'v/b/voltage': l10n.topicDisplayName_v_b_voltage,
      'v/b/temp': l10n.topicDisplayName_v_b_temp,
      'm/net/mdm/sq': l10n.topicDisplayName_m_net_mdm_sq,
      'v/e/valet': l10n.topicDisplayName_v_e_valet,
      'v/i/power': l10n.topicDisplayName_v_i_power,
      'v/i/temp': l10n.topicDisplayName_v_i_temp,
      'v/i/efficiency': l10n.topicDisplayName_v_i_efficiency,
      'v/b/energy/recd/total': l10n.topicDisplayName_v_b_energy_recd_total,
      'm/egpio/monitor': l10n.system_egpioMonitor,
      'm/net/mdm/temp': l10n.network_modemTemp,
      'v/b/range/speed': l10n.battery_rangeSpeed,
      'v/e/c/login': l10n.status_ctrlLogin,
      'v/e/c/config': l10n.status_ctrlConfig,
    };
  }

  String _getDisplayName(String relKey, Map<String, String> knownNames) {
    if (knownNames.containsKey(relKey)) return knownNames[relKey]!;
    String display = relKey
        .replaceAll('/', ' ')
        .replaceAll('.', ' ')
        .replaceAll('_', ' ')
        .trim();
    return display.split(' ').map((word) {
      if (word.isEmpty) return '';
      final upper = word.toUpperCase();
      if (upper == 'SOC' || upper == 'SOH' || upper == 'VIN') return upper;
      return '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}';
    }).join(' ');
  }

  // The search matches depend on the query, the locale and which metrics
  // exist, not on their values, which arrive with every message. So a metric is
  // matched once per query, the sort runs when the set of matches changes, and
  // values are read when a card is built.
  String _matchQuery = '';
  String _matchLocale = '';
  Map<String, String> _knownNames = const {};

  /// Every metric seen under the current query: its result, or null when it
  /// does not match.
  final Map<String, _MetricResult?> _matchByKey = {};
  Set<String> _resultKeys = const {};
  List<_MetricResult> _results = const [];

  List<_MetricResult> _searchResults(
    Iterable<String> metricKeys,
    AppLocalizations l10n,
    String query,
  ) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return const [];
    if (q != _matchQuery || l10n.localeName != _matchLocale) {
      _matchQuery = q;
      _matchLocale = l10n.localeName;
      _knownNames = _buildDisplayNames(l10n);
      _matchByKey.clear();
      _resultKeys = const {};
      _results = const [];
    }

    final matched = <String>{};
    for (final slashKey in metricKeys) {
      final result =
          _matchByKey.putIfAbsent(slashKey, () => _matchMetric(slashKey, q));
      if (result != null) matched.add(slashKey);
    }
    if (!setEquals(matched, _resultKeys)) {
      _resultKeys = matched;
      _results = [for (final key in matched) _matchByKey[key]!]
        ..sort((a, b) => a.displayName.compareTo(b.displayName));
    }
    return _results;
  }

  _MetricResult? _matchMetric(String slashKey, String q) {
    final displayName = _getDisplayName(slashKey, _knownNames);
    final dotKey = slashKey.replaceAll('/', '.');
    final matches = displayName.toLowerCase().contains(q) ||
        dotKey.contains(q) ||
        slashKey.contains(q);
    if (!matches) return null;
    return _MetricResult(
        displayName: displayName, topicKey: dotKey, slashKey: slashKey);
  }

  String _formatValue(dynamic value, AppSettingsProvider settingsProvider) {
    if (value == null) return 'N/A';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is num) return settingsProvider.formatNumber(value);
    if (value is List) return '[${value.length}]';
    final str = value.toString();
    if (str.isEmpty) return 'N/A';
    if (str.contains(',') && str.length > 20) {
      final count = str.split(',').length;
      return '[$count values]';
    }
    if (str.length > 18) return '${str.substring(0, 15)}…';
    return str;
  }

  Widget Function(bool)? _getScreenBuilderForTopic(String slashKey) {
    if (slashKey.startsWith('v/b/12v/') || slashKey.startsWith('v/c/12v/')) {
      return (isTablet) => Battery12vInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('v/b/energy/') || slashKey.startsWith('v/b/coulomb/') || slashKey.startsWith('v/c/')) {
      return (isTablet) => ChargingInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('v/b/')) {
      return (isTablet) => BatteryInfoScreen(
            showAppBar: !isTablet,
            scrollToTopic: slashKey,
            onFeatureSelected: isTablet ? widget.onFeatureSelected : null,
          );
    }
    if (slashKey.startsWith('v/e/') ||
        slashKey.startsWith('v/d/') ||
        slashKey.startsWith('v/t/')) {
      return (isTablet) => VehicleStatusScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('v/p/')) {
      return (isTablet) => LocationInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('v/i/') || slashKey.startsWith('v/m/')) {
      return (isTablet) => InverterInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('v/g/')) {
      return (isTablet) => GeneratorInfoScreen(showAppBar: !isTablet);
    }
    if (slashKey.startsWith('m/net/')) {
      return (isTablet) => NetworkInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('m/')) {
      return (isTablet) => SystemInfoScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    if (slashKey.startsWith('x')) {
      return (isTablet) => VehicleSpecificMetricsScreen(showAppBar: !isTablet, scrollToTopic: slashKey);
    }
    return null;
  }

  Widget _buildSearchField(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Card(
      key: widget.hintSearchKey,
      elevation: theme.cardTheme.elevation,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      margin: theme.cardTheme.margin,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l10n.remoteFeatures_searchHint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.a11y_clearSearch,
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricResultCard(
      BuildContext context,
      _MetricResult result,
      dynamic rawValue,
      AppSettingsProvider settingsProvider,
      VoidCallback? onTap) {
    final theme = Theme.of(context);
    final formattedValue = _formatValue(rawValue, settingsProvider);
    return Card(
      elevation: theme.cardTheme.elevation,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      margin: theme.cardTheme.margin,
      child: ListTile(
        leading: Icon(Icons.analytics_outlined,
            color: AppColors.accentPrimary.withValues(alpha: 0.8)),
        title: Text(result.displayName,
            style: theme.textTheme.titleMedium
                ?.copyWith(color: AppColors.textPrimary)),
        subtitle: Text(
          result.topicKey,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'RobotoMono',
            color: AppColors.textTertiary,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formattedValue,
              style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppColors.textTertiary),
            ],
          ],
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _buildNoResultsCard(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(Icons.search_off_outlined,
                color: AppColors.textTertiary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(l10n.remoteFeatures_searchNoResults,
                  style: theme.textTheme.bodyMedium),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    // The menu depends on one metric (whether the vehicle has a generator) plus
    // the transport, which [watchMetrics] covers.
    final ovmsProvider = context.watchMetrics(const [constants.topicVGMode]);
    final settingsProvider = context.watch<AppSettingsProvider>();
    final hasQuery = _searchQuery.trim().isNotEmpty;

    Widget bodyContent;

    if (hasQuery) {
      // The only subtree that needs every metric message. A widget of its own, so
      // the subscription stays scoped to it and gated on tab visibility.
      bodyContent = _AllMetricsScope(
        builder: (context, provider) {
          final allMetrics = provider.getAllMetricsData();
          final results = _searchResults(allMetrics.keys, l10n, _searchQuery);

          // Two fixed leading slots (search field, spacer) ahead of the results;
          // `.builder`, since a query can match hundreds of metrics.
          const leading = 2;
          return ListView.builder(
            padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
            itemCount: leading + (results.isEmpty ? 1 : results.length),
            itemBuilder: (context, index) {
              if (index == 0) return _buildSearchField(context, l10n);
              if (index == 1) return const SizedBox(height: 12);
              if (results.isEmpty) return _buildNoResultsCard(context, l10n);

              final r = results[index - leading];
              final screenBuilder = _getScreenBuilderForTopic(r.slashKey);
              VoidCallback? onTap;
              if (screenBuilder != null) {
                onTap = () {
                  if (widget.onFeatureSelected != null) {
                    widget.onFeatureSelected!(
                        screenBuilder(true), r.displayName);
                  } else {
                    Navigator.push(context,
                        MaterialPageRoute(builder: (_) => screenBuilder(false)));
                  }
                };
              }
              return _buildMetricResultCard(context, r,
                  allMetrics[r.slashKey], settingsProvider, onTap);
            },
          );
        },
      );
    } else {
      // The table in `more_views.dart`, shared with the dashboard's buttons.
      final features = [
        for (final view in moreViews)
          if (view.isAvailable(ovmsProvider))
            _FeatureItem(
              title: view.title(l10n),
              icon: view.icon,
              hintKey: view.id == 'view_timeline' ? widget.hintTimelineKey : null,
              screenBuilder: (isTablet) =>
                  view.builder(isTablet, widget.onFeatureSelected),
            ),
      ];

      // Not lazy: the shell's hint can only scroll to a card that exists, and
      // the timeline entry is far down.
      bodyContent = SingleChildScrollView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSearchField(context, l10n),
            const SizedBox(height: 12),
            ...features.map((item) => Card(
                  key: item.hintKey,
                  elevation: theme.cardTheme.elevation,
                  shape: theme.cardTheme.shape,
                  color: theme.cardTheme.color,
                  margin: theme.cardTheme.margin,
                  child: ListTile(
                    leading: Icon(item.icon,
                        color: AppColors.accentPrimary.withValues(alpha: 0.8)),
                    title: Text(item.title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(color: AppColors.textPrimary)),
                    trailing: Icon(Icons.arrow_forward_ios_rounded,
                        size: 16, color: AppColors.textTertiary),
                    onTap: () {
                      if (widget.onFeatureSelected != null) {
                        widget.onFeatureSelected!(
                            item.screenBuilder(true), item.title);
                      } else {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (context) => item.screenBuilder(false)),
                        );
                      }
                    },
                  ),
                )),
          ],
        ),
      );
    }

    if (widget.isTabletView) {
      return bodyContent;
    }

    return Scaffold(body: bodyContent);
  }
}

class _FeatureItem {
  final String title;
  final IconData icon;
  final Widget Function(bool isTabletView) screenBuilder;

  /// The target of a hint that points at this entry.
  final GlobalKey? hintKey;

  _FeatureItem(
      {required this.title,
      required this.icon,
      required this.screenBuilder,
      this.hintKey});
}

/// One metric that matches the query, without its value, which changes with
/// every message.
class _MetricResult {
  final String displayName;
  final String topicKey;  // dot notation for display
  final String slashKey;  // slash notation for routing

  const _MetricResult({
    required this.displayName,
    required this.topicKey,
    required this.slashKey,
  });
}

/// Subscribes to every metric for the search results, whose topic set is a
/// free-text query, and hands the provider to [builder].
///
/// A widget of its own, so the subscription does not reach the static tiles
/// around it. Uses [MetricWatch.watchAllMetrics], which respects
/// [TabVisibility]; a `Consumer` would rebuild an invisible tab.
class _AllMetricsScope extends StatelessWidget {
  final Widget Function(BuildContext context, OvmsDataProvider provider) builder;

  const _AllMetricsScope({required this.builder});

  @override
  Widget build(BuildContext context) =>
      builder(context, context.watchAllMetrics());
}
