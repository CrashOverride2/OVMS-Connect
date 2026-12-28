import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

class BehaviorSettingsScreen extends StatefulWidget {
  static const metricRefreshSection = 'metric_refresh';
  static const refreshDelaySection = 'refresh_delay';
  static const statisticsSection = 'statistics';
  static const displaySection = 'display';
  static const automationSection = 'automation';

  final String? initialSection;

  const BehaviorSettingsScreen({super.key, this.initialSection});

  @override
  State<BehaviorSettingsScreen> createState() => _BehaviorSettingsScreenState();
}

class _BehaviorSettingsScreenState extends State<BehaviorSettingsScreen> {
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    BehaviorSettingsScreen.metricRefreshSection: GlobalKey(),
    BehaviorSettingsScreen.refreshDelaySection: GlobalKey(),
    BehaviorSettingsScreen.statisticsSection: GlobalKey(),
    BehaviorSettingsScreen.displaySection: GlobalKey(),
    BehaviorSettingsScreen.automationSection: GlobalKey(),
  };

  String? _highlightedSection;
  bool _initialFocusApplied = false;

  @override
  void initState() {
    super.initState();
    _scheduleInitialSectionFocus();
  }

  void _tryFocusInitialSection() {
    final target = widget.initialSection;
    if (_initialFocusApplied || target == null) return;
    final key = _sectionKeys[target];
    if (key?.currentContext == null) return;
    _focusSection(target);
  }

  Future<void> _focusSection(String sectionId) async {
    final key = _sectionKeys[sectionId];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    if (mounted) setState(() => _highlightedSection = sectionId);
    await _scrollToSection(targetContext);
    _initialFocusApplied = true;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _highlightedSection == sectionId) {
        setState(() => _highlightedSection = null);
      }
    });
  }

  Future<void> _scrollToSection(BuildContext targetContext) async {
    if (!_scrollController.hasClients) return;
    final renderObject = targetContext.findRenderObject();
    if (renderObject == null) return;
    final viewport = RenderAbstractViewport.of(renderObject);
    final targetOffset =
        viewport.getOffsetToReveal(renderObject, 0.12).offset;
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    await _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  void _scheduleInitialSectionFocus() {
    for (final delay in const [
      Duration(milliseconds: 0),
      Duration(milliseconds: 120),
      Duration(milliseconds: 320),
      Duration(milliseconds: 650),
      Duration(milliseconds: 1000),
      Duration(milliseconds: 1400),
    ]) {
      Future.delayed(delay, () {
        if (!mounted || _initialFocusApplied) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _tryFocusInitialSection();
        });
      });
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialFocusApplied && widget.initialSection != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tryFocusInitialSection();
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.generalAppSettings_sectionBehaviorTitle,
          style: theme.appBarTheme.titleTextStyle,
        ),
      ),
      body: Consumer<AppSettingsProvider>(
        builder: (context, settingsProvider, child) {
          return SafeArea(
            bottom: true,
            child: SingleChildScrollView(
              key: _scrollViewKey,
              controller: _scrollController,
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  children: [
                    _buildMetricRefreshSettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildCommandSettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildStatisticsBarSettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildDisplaySettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildAutomationSettingsSection(context, settingsProvider),
                    const SizedBox(height: 280),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _wrapSectionCard({required String sectionId, required Widget child}) {
    final theme = Theme.of(context);
    final highlighted = _highlightedSection == sectionId;
    return AnimatedContainer(
      key: _sectionKeys[sectionId],
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: highlighted
            ? theme.colorScheme.primary.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        border: highlighted
            ? Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                width: 1.3,
              )
            : null,
      ),
      child: child,
    );
  }

  Widget _buildMetricRefreshSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: BehaviorSettingsScreen.metricRefreshSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_metricRefreshMethod,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_metricRefreshMethodDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<MetricRefreshMethod>(
                groupValue: provider.metricRefreshMethod,
                onChanged: (MetricRefreshMethod? value) {
                  if (value != null) provider.setMetricRefreshMethod(value);
                },
                child: Column(
                  children: [
                    RadioListTile<MetricRefreshMethod>(
                      title: Text(
                          l10n.generalAppSettings_metricRefreshMethodLegacy),
                      subtitle: Text(
                        l10n.generalAppSettings_metricRefreshMethodLegacySub,
                      ),
                      value: MetricRefreshMethod.legacy,
                    ),
                    RadioListTile<MetricRefreshMethod>(
                      title: Text(
                        l10n.generalAppSettings_metricRefreshMethodRequestTopic,
                      ),
                      subtitle: Text(
                        l10n.generalAppSettings_metricRefreshMethodRequestTopicSub,
                      ),
                      value: MetricRefreshMethod.byRequestTopic,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommandSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: BehaviorSettingsScreen.refreshDelaySection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_refreshDelayTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_refreshDelayDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.hourglass_bottom_outlined,
                    color: theme.iconTheme.color,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Slider(
                      value: provider.postCommandDelaySeconds.toDouble(),
                      min: kPostCommandDelayMinSeconds.toDouble(),
                      max: kPostCommandDelayMaxSeconds.toDouble(),
                      divisions: kPostCommandDelayMaxSeconds - kPostCommandDelayMinSeconds,
                      label: l10n
                          .durationSeconds(provider.postCommandDelaySeconds),
                      onChanged: (double value) {
                        provider.setPostCommandDelay(value.toInt());
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    l10n.durationSeconds(provider.postCommandDelaySeconds),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDisplaySettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: BehaviorSettingsScreen.displaySection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_displayTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.generalAppSettings_keepScreenOnTitle),
                subtitle: Text(l10n.generalAppSettings_keepScreenOnDesc),
                value: provider.keepScreenOn,
                onChanged: (value) => provider.setKeepScreenOn(value),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// A security surface: the `ovmsconnect://` intent filter is BROWSABLE, so any
  /// app or web page can open a deep link. The toggle stays off unless the user
  /// needs unattended automations.
  Widget _buildAutomationSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: BehaviorSettingsScreen.automationSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.settings_automationTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.settings_allowUnattendedDeepLinks),
                subtitle: Text(l10n.settings_allowUnattendedDeepLinksSubtitle),
                value: provider.allowUnattendedDeepLinks,
                onChanged: (value) =>
                    provider.setAllowUnattendedDeepLinks(value),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatisticsBarSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: BehaviorSettingsScreen.statisticsSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_statsBarModeTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_statsBarModeDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<bool>(
                groupValue: provider.useDateCorrectStatisticsBars,
                onChanged: (bool? value) {
                  if (value != null) {
                    provider.setUseDateCorrectStatisticsBars(value);
                  }
                },
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      title: Text(l10n.generalAppSettings_statsBarModeActual),
                      subtitle: Text(
                        l10n.generalAppSettings_statsBarModeActualSub,
                      ),
                      value: false,
                    ),
                    RadioListTile<bool>(
                      title: Text(
                        l10n.generalAppSettings_statsBarModeDateCorrect,
                      ),
                      subtitle: Text(
                        l10n.generalAppSettings_statsBarModeDateCorrectSub,
                      ),
                      value: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
