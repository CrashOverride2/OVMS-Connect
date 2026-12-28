import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_themes.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/custom_app_theme_editor_screen.dart';
import 'package:provider/provider.dart';

class AppearanceSettingsScreen extends StatefulWidget {
  static const themeSection = 'theme';
  static const fontSection = 'font';
  static const languageSection = 'language';
  static const metricLayoutSection = 'metric_layout';

  final String? initialSection;

  const AppearanceSettingsScreen({super.key, this.initialSection});

  @override
  State<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState extends State<AppearanceSettingsScreen> {
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    AppearanceSettingsScreen.themeSection: GlobalKey(),
    AppearanceSettingsScreen.fontSection: GlobalKey(),
    AppearanceSettingsScreen.languageSection: GlobalKey(),
    AppearanceSettingsScreen.metricLayoutSection: GlobalKey(),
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
          l10n.generalAppSettings_sectionAppearanceTitle,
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
                    _buildThemeSettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildFontSettingsSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildMetricLayoutSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildLanguageSettingsSection(context, settingsProvider),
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

  Widget _buildThemeSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: AppearanceSettingsScreen.themeSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_themeTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_themeDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  // A SegmentedButton cannot scroll, and three icon+label segments overflow
                  // a narrow phone in the longer languages. Icons only there; the tooltip
                  // names the mode.
                  final compact = constraints.maxWidth < 340;
                  return SegmentedButton<AppThemeMode>(
                    segments: [
                      ButtonSegment(
                        value: AppThemeMode.system,
                        icon: const Icon(Icons.brightness_auto_outlined),
                        label: compact ? null : Text(l10n.themeMode_system),
                        tooltip: compact
                            ? l10n.themeMode_system
                            : l10n.themeMode_systemDesc,
                      ),
                      ButtonSegment(
                        value: AppThemeMode.light,
                        icon: const Icon(Icons.light_mode_outlined),
                        label: compact ? null : Text(l10n.themeMode_light),
                        tooltip: compact ? l10n.themeMode_light : null,
                      ),
                      ButtonSegment(
                        value: AppThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_outlined),
                        label: compact ? null : Text(l10n.themeMode_dark),
                        tooltip: compact ? l10n.themeMode_dark : null,
                      ),
                    ],
                    selected: {provider.appThemeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        provider.setAppThemeMode(selection.first),
                  );
                },
              ),
              if (provider.appThemeMode == AppThemeMode.system) ...[
                const SizedBox(height: 8),
                Text(l10n.themeMode_systemDesc,
                    style: theme.textTheme.labelMedium),
              ],
              const SizedBox(height: 16),
              const Divider(),
              _buildThemePicker(context, provider, Brightness.light),
              const SizedBox(height: 16),
              _buildThemePicker(context, provider, Brightness.dark),
            ],
          ),
        ),
      ),
    );
  }

  /// Theme picker for one mode. Both modes are always shown, so the pair can be
  /// configured before the mode switches.
  Widget _buildThemePicker(
    BuildContext context,
    AppSettingsProvider provider,
    Brightness brightness,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isDark = brightness == Brightness.dark;
    final selectedKey = provider.themeKeyFor(brightness);
    final isActive = theme.brightness == brightness;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              isDark ? l10n.theme_forDarkMode : l10n.theme_forLightMode,
              style: theme.textTheme.titleMedium,
            ),
            if (isActive) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(l10n.theme_activeNow,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.primary)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: selectedKey,
          decoration: InputDecoration(
            labelText: l10n.generalAppSettings_themeDropdown,
          ),
          items: AppThemes.themeNamesFor(brightness).entries.map((entry) {
            return DropdownMenuItem<String>(
              value: entry.key,
              child: Text(
                  entry.key == AppThemes.customKey
                      ? l10n.theme_custom
                      : entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (String? newKey) {
            if (newKey != null) provider.setTheme(newKey, brightness);
          },
        ),
        if (selectedKey == AppThemes.customKey) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CustomAppThemeEditorScreen(brightness: brightness),
                  ),
                );
              },
              icon: const Icon(Icons.palette_outlined),
              label: Text(l10n.customTheme_editColors),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFontSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    // Same choices and order as the PyOVMS web UI. Keys must be in
    // [availableFontFamilyKeys], or the choice does not survive a reload.
    const fontNames = {
      systemFontFamilyKey: 'System (Default)',
      'RobotoMono': 'Roboto Mono',
      'DroidSansMono': 'Droid Sans Mono',
    };
    assert(fontNames.keys.toSet().containsAll(availableFontFamilyKeys) &&
        availableFontFamilyKeys.containsAll(fontNames.keys));

    return _wrapSectionCard(
      sectionId: AppearanceSettingsScreen.fontSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_fontFamilyTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_fontFamilyDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: provider.fontFamily,
                decoration: InputDecoration(
                  labelText: l10n.generalAppSettings_fontFamilyDropdown,
                ),
                items: fontNames.entries.map((entry) {
                  return DropdownMenuItem<String>(
                    value: entry.key,
                    child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (String? newKey) {
                  if (newKey != null) {
                    provider.setFontFamily(newKey);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Tiles or list for the trip- and charge-detail key figures; one choice
  /// governs both screens.
  Widget _buildMetricLayoutSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return _wrapSectionCard(
      sectionId: AppearanceSettingsScreen.metricLayoutSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.metric_layoutTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.metric_layoutDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<MetricLayoutStyle>(
                  segments: [
                    ButtonSegment(
                      value: MetricLayoutStyle.tiles,
                      icon: const Icon(Icons.grid_view_outlined),
                      label: Text(l10n.metric_layoutTiles),
                    ),
                    ButtonSegment(
                      value: MetricLayoutStyle.list,
                      icon: const Icon(Icons.view_list_outlined),
                      label: Text(l10n.metric_layoutList),
                    ),
                  ],
                  selected: {provider.metricLayoutStyle},
                  showSelectedIcon: false,
                  onSelectionChanged: (selection) =>
                      provider.setMetricLayoutStyle(selection.first),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    const languageNames = {
      'en': 'English',
      'de': 'Deutsch (German)',
      'es': 'Español (Spanish)',
      'fr': 'Français (French)',
    };

    return _wrapSectionCard(
      sectionId: AppearanceSettingsScreen.languageSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_languageTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_languageDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: provider.localeCode,
                decoration: InputDecoration(
                  labelText: l10n.generalAppSettings_languageDropdown,
                ),
                items: AppLocalizations.supportedLocales.map((locale) {
                  return DropdownMenuItem<String>(
                    value: locale.languageCode,
                    child: Text(
                      languageNames[locale.languageCode] ?? locale.languageCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (String? newKey) {
                  if (newKey != null) {
                    provider.setLocale(newKey);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
