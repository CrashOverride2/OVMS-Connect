/// The detail-info screens, as data: [MetricDetailView] renders a list of
/// [MetricSection]s with app bar, pull-to-refresh, empty state and
/// scroll-to-a-metric.
///
/// Rebuild structure: the view subscribes only to which rows exist
/// ([BuildContext.watchMetricPresence]) and each row to its own value
/// ([BuildContext.watchMetric]), so a changed reading repaints one card.
library;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/metric_display_card.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';

/// How a metric's stored value becomes the text on its card; anything else
/// uses [MetricField.customValue].
enum MetricFormat {
  /// The raw value; [MetricDisplayCard] renders bools, lists and numbers in its
  /// own way. The right choice for anything non-numeric.
  raw,

  /// `formatNumber`: a bare localized number, usually paired with a [unit].
  number,

  /// `formatTemperature`: °C/°F, carries its own unit, so do not set [unit].
  temperature,

  /// `formatTemperatureDifference`: for a deviation, which is scaled but not
  /// offset in °F. Carries its own unit.
  temperatureDifference,

  /// `formatDistance`: km/mi, carries its own unit.
  distance,

  /// `formatSmallDistance`: m/ft, carries its own unit.
  smallDistance,

  /// `formatSpeed`: km/h or mph, carries its own unit.
  speed,

  /// `formatUtcTime`: a module timestamp in the user's local zone.
  utcTime,

  /// A list, rendered as its comma-joined entries.
  list,
}

/// Everything needed to render one metric as a card. [title] takes the
/// localizations so the table can be a `const` top-level list.
class MetricField {
  const MetricField({
    required this.topic,
    required this.title,
    this.extraTopics = const [],
    this.icon,
    this.unit,
    this.format = MetricFormat.raw,
    this.precision,
    this.isBoolSpecial = false,
    this.boolValueType = BoolValueType.generic,
    this.customValue,
    this.visibleWhen,
  });

  /// Relative metric topic, e.g. `v/b/soc`. Its presence decides whether the
  /// row is shown; a derived row names the one it cannot be computed without.
  final String topic;

  /// Further topics a computed row reads. Subscribed alongside [topic] and part
  /// of the screen's presence digest, so the screen is not declared empty while
  /// one of them is the only thing present.
  final List<String> extraTopics;

  final String Function(AppLocalizations l10n) title;
  final IconData? icon;

  /// Unit suffix. Leave null for the formats that carry their own.
  final String? unit;

  final MetricFormat format;

  /// Maximum decimal places; trailing zeros are not padded. Null means the
  /// formatter's default (two for [MetricFormat.number]).
  final int? precision;

  /// Colours a boolean green/red.
  final bool isBoolSpecial;
  final BoolValueType boolValueType;

  /// Produces a value none of the [MetricFormat]s can.
  final String? Function(MetricValueContext ctx)? customValue;

  /// Extra condition on top of "the metric has a usable value", for rows that
  /// only make sense in some vehicle state (e.g. plugged in).
  final bool Function(OvmsDataProvider data)? visibleWhen;
}

/// What [MetricField.customValue] is handed.
class MetricValueContext {
  const MetricValueContext({
    required this.raw,
    required this.data,
    required this.settings,
    required this.l10n,
  });

  /// The metric's stored value, already read for [MetricField.topic].
  final dynamic raw;
  final OvmsDataProvider data;
  final AppSettingsProvider settings;
  final AppLocalizations l10n;
}

/// A group of fields, optionally under a heading; hidden with its heading when
/// no field has a value.
class MetricSection {
  const MetricSection({this.title, required this.fields});

  /// Null for a flat list without heading.
  final String Function(AppLocalizations l10n)? title;
  final List<MetricField> fields;
}

/// Renders [sections] as headings and [MetricFieldRow]s, skipping fields
/// without a value and sections left empty.
///
/// For screens that cannot use [MetricDetailView] because they draw charts and
/// keep their own state. [data] is the provider already subscribed to with
/// [BuildContext.watchMetricPresence].
List<Widget> buildMetricSections(
  BuildContext context,
  List<MetricSection> sections, {
  required OvmsDataProvider data,
  String? scrollToTopic,
  GlobalKey? scrollKey,
}) {
  final theme = Theme.of(context);
  final l10n = AppLocalizations.of(context)!;
  final children = <Widget>[];
  var usedScrollKey = false;

  for (final section in sections) {
    final visible = [
      for (final field in section.fields)
        if (data.isMetricValidAndNotEmpty(field.topic) &&
            (field.visibleWhen?.call(data) ?? true))
          field,
    ];
    if (visible.isEmpty) continue;

    if (children.isNotEmpty) children.add(const SizedBox(height: 10));

    final sectionTitle = section.title;
    if (sectionTitle != null) {
      children.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
        child: Text(
          sectionTitle(l10n),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.accentPrimary,
          ),
        ),
      ));
    }

    for (final field in visible) {
      final row = MetricFieldRow(field: field);
      // Only the first row for a topic gets the key: a derived row can share
      // its topic with the plain reading, and a duplicate GlobalKey throws.
      if (scrollKey != null && field.topic == scrollToTopic && !usedScrollKey) {
        usedScrollKey = true;
        children.add(SizedBox(key: scrollKey, child: row));
      } else {
        children.add(row);
      }
    }
  }
  return children;
}

/// Every topic [sections] reads, for [BuildContext.watchMetricPresence].
List<String> collectSectionTopics(List<MetricSection> sections) => [
      for (final s in sections)
        for (final f in s.fields) ...[f.topic, ...f.extraTopics],
    ];

/// Renders [sections] as a pull-to-refresh list of metric cards.
class MetricDetailView extends StatefulWidget {
  const MetricDetailView({
    super.key,
    required this.sections,
    required this.title,
    required this.dataTypeLabel,
    this.refreshPatterns = const [],
    this.refreshSpecificMetrics = const [],
    this.showAppBar = true,
    this.scrollToTopic,
    this.leading = const [],
    this.trailing = const [],
    this.listPadding,
  });

  final List<MetricSection> sections;

  /// App-bar title, and the noun used in the refresh and empty-state messages.
  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) dataTypeLabel;

  /// Passed to `refreshMetricsForScreen` on first build and on pull-to-refresh.
  final List<String> refreshPatterns;
  final List<String> refreshSpecificMetrics;

  final bool showAppBar;

  /// Scrolls this metric's card into view once laid out, for links from other
  /// screens.
  final String? scrollToTopic;

  /// Screen-specific widgets above and below the generated sections.
  final List<Widget> leading;
  final List<Widget> trailing;

  /// Overrides the default list padding. The system navigation inset is added
  /// either way, so pass only the base inset.
  final EdgeInsets? listPadding;

  @override
  State<MetricDetailView> createState() => _MetricDetailViewState();
}

class _MetricDetailViewState extends State<MetricDetailView> {
  final GlobalKey _scrollKey = GlobalKey();

  late List<String> _allTopics = _collectTopics();

  List<String> _collectTopics() => collectSectionTopics(widget.sections);

  @override
  void didUpdateWidget(MetricDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sections, widget.sections)) {
      _allTopics = _collectTopics();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh(showFeedback: false);
      if (widget.scrollToTopic != null) _scrollToHighlight();
    });
  }

  void _scrollToHighlight() {
    final ctx = _scrollKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOut,
    );
  }

  Future<void> _refresh({required bool showFeedback}) async {
    final data = context.read<OvmsDataProvider>();
    final settings = context.read<AppSettingsProvider>();
    final l10n = AppLocalizations.of(context)!;

    if (data.connectionStatus != OvmsMqttState.connected) {
      // Silent on the automatic first pass: the empty state already says the
      // app is offline.
      if (showFeedback && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(l10n.error_notConnected),
          backgroundColor: AppColors.warning,
          duration: const Duration(seconds: 2),
        ));
      }
      return;
    }

    // The initial pass applies only to the request-topic mode; the others get
    // their values pushed.
    if (!showFeedback &&
        settings.metricRefreshMethod != MetricRefreshMethod.byRequestTopic) {
      return;
    }

    await data.refreshMetricsForScreen(
      refreshAll: false,
      patterns: widget.refreshPatterns,
      specificMetrics: widget.refreshSpecificMetrics,
    );

    if (showFeedback && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l10n.detailScreen_refreshing(widget.dataTypeLabel(l10n))),
        backgroundColor: AppColors.info,
        duration: const Duration(seconds: 1),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Presence only; the values live in the rows. See the library doc.
    final data = context.watchMetricPresence(_allTopics);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final sectionWidgets = buildMetricSections(
      context,
      widget.sections,
      data: data,
      scrollToTopic: widget.scrollToTopic,
      scrollKey: _scrollKey,
    );
    final children = <Widget>[...widget.leading, ...sectionWidgets];
    final renderedAnySection = sectionWidgets.isNotEmpty;

    if (!renderedAnySection && widget.leading.isEmpty) {
      children.add(Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            data.connectionStatus == OvmsMqttState.connected
                ? l10n.detailScreen_noData(widget.dataTypeLabel(l10n))
                : l10n.detailScreen_notConnected(widget.dataTypeLabel(l10n)),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: AppColors.textTertiary),
            textAlign: TextAlign.center,
          ),
        ),
      ));
    }

    children.addAll(widget.trailing);

    final basePadding =
        widget.listPadding ?? const EdgeInsets.fromLTRB(4, 4, 4, 8);

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(widget.title(l10n),
                  style: theme.appBarTheme.titleTextStyle),
            )
          : null,
      body: MetricRefreshIndicator(
        onRefresh: () => _refresh(showFeedback: true),
        child: ListView(
          padding: withBottomSystemInset(context, basePadding),
          children: children,
        ),
      ),
    );
  }
}

/// One metric card, subscribed to exactly one metric. Public for screens with
/// a hand-built layout.
class MetricFieldRow extends StatelessWidget {
  const MetricFieldRow({super.key, required this.field});

  final MetricField field;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Unit system and locale change the rendered value.
    final settings = context.watch<AppSettingsProvider>();

    final raw = field.format == MetricFormat.list
        ? context.watchListMetric(field.topic)
        : context.watchMetric(field.topic);
    for (final extra in field.extraTopics) {
      context.watchMetric(extra);
    }

    return MetricDisplayCard(
      title: field.title(l10n),
      value: _value(context, raw, settings, l10n),
      unit: field.unit,
      icon: field.icon,
      isBoolSpecial: field.isBoolSpecial,
      boolValueType: field.boolValueType,
    );
  }

  dynamic _value(
    BuildContext context,
    dynamic raw,
    AppSettingsProvider settings,
    AppLocalizations l10n,
  ) {
    final custom = field.customValue;
    if (custom != null) {
      return custom(MetricValueContext(
        raw: raw,
        data: context.read<OvmsDataProvider>(),
        settings: settings,
        l10n: l10n,
      ));
    }

    final p = field.precision;
    switch (field.format) {
      case MetricFormat.raw:
      case MetricFormat.list:
        return raw;
      case MetricFormat.number:
        return settings.formatNumber(raw, precision: p ?? 2);
      case MetricFormat.temperature:
        return p == null
            ? settings.formatTemperature(l10n, raw)
            : settings.formatTemperature(l10n, raw, precision: p);
      case MetricFormat.temperatureDifference:
        return p == null
            ? settings.formatTemperatureDifference(l10n, raw)
            : settings.formatTemperatureDifference(l10n, raw, precision: p);
      case MetricFormat.distance:
        return p == null
            ? settings.formatDistance(l10n, raw)
            : settings.formatDistance(l10n, raw, precision: p);
      case MetricFormat.smallDistance:
        return p == null
            ? settings.formatSmallDistance(l10n, raw)
            : settings.formatSmallDistance(l10n, raw, precision: p);
      case MetricFormat.speed:
        return p == null
            ? settings.formatSpeed(l10n, raw)
            : settings.formatSpeed(l10n, raw, precision: p);
      case MetricFormat.utcTime:
        return formatters.formatUtcTime(raw, settings.localeCode);
    }
  }
}
