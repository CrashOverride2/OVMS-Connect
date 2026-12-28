import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/display_units.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

class UnitSettingsScreen extends StatefulWidget {
  static const unitSystemSection = 'unit_system';
  static const temperatureSection = 'temperature';
  static const pressureSection = 'pressure';
  static const consumptionSection = 'consumption';

  final String? initialSection;

  const UnitSettingsScreen({
    super.key,
    this.initialSection,
  });

  @override
  State<UnitSettingsScreen> createState() => _UnitSettingsScreenState();
}

class _UnitSettingsScreenState extends State<UnitSettingsScreen> {
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    UnitSettingsScreen.unitSystemSection: GlobalKey(),
    UnitSettingsScreen.temperatureSection: GlobalKey(),
    UnitSettingsScreen.pressureSection: GlobalKey(),
    UnitSettingsScreen.consumptionSection: GlobalKey(),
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
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    _focusSection(target);
  }

  Future<void> _focusSection(String sectionId) async {
    final key = _sectionKeys[sectionId];
    final targetContext = key?.currentContext;
    if (targetContext == null) return;

    if (mounted) {
      setState(() => _highlightedSection = sectionId);
    }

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

    final targetOffset = viewport.getOffsetToReveal(renderObject, 0.12).offset;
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

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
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

  Widget _wrapSection({
    required String sectionId,
    required Widget child,
  }) {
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
        title: Text(l10n.unit_title, style: theme.appBarTheme.titleTextStyle),
      ),
      body: Consumer<AppSettingsProvider>(
        builder: (context, settingsProvider, child) {
          return SafeArea(
            child: SingleChildScrollView(
              key: _scrollViewKey,
              controller: _scrollController,
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Column(
                  children: [
                    _buildUnitSystemSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildTemperatureUnitSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildPressureUnitSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildConsumptionUnitSection(context, settingsProvider),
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

  Widget _buildUnitSystemSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSection(
      sectionId: UnitSettingsScreen.unitSystemSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.unit_measurementSystemTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: AppColors.accentPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.unit_measurementSystemDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              // On V2 the module states its unit, so the radios could not change
              // anything; show the reason instead of omitting the setting.
              if (provider.unitSystemComesFromModule)
                _fromModuleNote(context, l10n, provider)
              else
                RadioGroup<UnitSystem>(
                  groupValue: provider.unitSystem,
                  onChanged: (UnitSystem? value) {
                    if (value != null) provider.setUnitSystem(value);
                  },
                  child: Column(
                    children: [
                      // Only two options: no transport delivers "already imperial" values,
                      // and offering that would label kilometres as miles. Conversion:
                      // `core/utils/display_units.dart`.
                      RadioListTile<UnitSystem>(
                        title: Text(l10n.unitSystem_metric),
                        value: UnitSystem.metric,
                      ),
                      RadioListTile<UnitSystem>(
                        title: Text(l10n.unitSystem_imperial),
                        value: UnitSystem.imperialConverted,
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

  /// Shown in place of the distance radios when a V2 module dictates the unit.
  Widget _fromModuleNote(
      BuildContext context, AppLocalizations l10n, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: AppColors.info),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.unit_fromModuleTitle,
                    style: theme.textTheme.bodyMedium),
                const SizedBox(height: 4),
                Text(
                  l10n.unit_fromModuleBody(showsImperial(provider.unitSystem)
                      ? l10n.unitSystem_imperial
                      : l10n.unitSystem_metric),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemperatureUnitSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSection(
      sectionId: UnitSettingsScreen.temperatureSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.unit_temperatureTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: AppColors.accentPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.unit_temperatureDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<TemperatureUnit>(
                groupValue: provider.temperatureUnit,
                onChanged: (TemperatureUnit? value) {
                  if (value != null) provider.setTemperatureUnit(value);
                },
                child: Column(
                  children: [
                    RadioListTile<TemperatureUnit>(
                      title: Text(l10n.temperatureUnit_celsius),
                      value: TemperatureUnit.celsius,
                    ),
                    RadioListTile<TemperatureUnit>(
                      title: Text(l10n.temperatureUnit_fahrenheit),
                      value: TemperatureUnit.fahrenheitConverted,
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

  Widget _buildPressureUnitSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSection(
      sectionId: UnitSettingsScreen.pressureSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.unit_pressureTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: AppColors.accentPrimary),
              ),
              const SizedBox(height: 8),
              Text(l10n.unit_pressureDesc, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              RadioGroup<PressureUnit>(
                groupValue: provider.pressureUnit,
                onChanged: (PressureUnit? value) {
                  if (value != null) provider.setPressureUnit(value);
                },
                child: Column(
                  children: [
                    const RadioListTile<PressureUnit>(
                      title: Text('bar'),
                      value: PressureUnit.bar,
                    ),
                    const RadioListTile<PressureUnit>(
                      title: Text('psi'),
                      value: PressureUnit.psi,
                    ),
                    const RadioListTile<PressureUnit>(
                      title: Text('kPa'),
                      value: PressureUnit.kpa,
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

  Widget _buildConsumptionUnitSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isImperial = provider.unitSystem == UnitSystem.imperial ||
        provider.unitSystem == UnitSystem.imperialConverted;
    return _wrapSection(
      sectionId: UnitSettingsScreen.consumptionSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.unit_consumptionTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: AppColors.accentPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.unit_consumptionDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<ConsumptionUnit>(
                groupValue: provider.consumptionUnit,
                onChanged: (ConsumptionUnit? value) {
                  if (value != null) provider.setConsumptionUnit(value);
                },
                child: Column(
                  children: [
                    RadioListTile<ConsumptionUnit>(
                      title: Text(isImperial ? 'Wh / mi' : 'Wh / km'),
                      subtitle: Text(
                        isImperial ? l10n.unit_whPerMi : l10n.unit_whPerKm,
                      ),
                      value: ConsumptionUnit.whPerKm,
                    ),
                    RadioListTile<ConsumptionUnit>(
                      title: Text(isImperial ? 'kWh / 100mi' : 'kWh / 100km'),
                      subtitle: Text(
                        isImperial
                            ? l10n.unit_kwhPer100mi
                            : l10n.unit_kwhPer100km,
                      ),
                      value: ConsumptionUnit.kwhPer100km,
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
