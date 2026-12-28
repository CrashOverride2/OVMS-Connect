import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/cache_service.dart';
import 'package:ovms_connect/core/theme/map_themes.dart';
import 'package:ovms_connect/core/utils/auto_zoom.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/custom_map_theme_editor_screen.dart';
import 'package:provider/provider.dart';

class MapSettingsScreen extends StatefulWidget {
  static const mapProviderSection = 'map_provider';
  static const cacheSection = 'cache';

  final String? initialSection;

  const MapSettingsScreen({super.key, this.initialSection});

  @override
  State<MapSettingsScreen> createState() => _MapSettingsScreenState();
}

class _MapSettingsScreenState extends State<MapSettingsScreen> {
  late final TextEditingController _protomapsUrlController;

  /// Leaving the URL field commits what was typed.
  final FocusNode _protomapsUrlFocus = FocusNode();

  /// Held for [dispose], where the context can no longer look it up.
  late final AppSettingsProvider _settings;
  final GlobalKey _scrollViewKey = GlobalKey();
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {
    MapSettingsScreen.mapProviderSection: GlobalKey(),
    MapSettingsScreen.cacheSection: GlobalKey(),
  };

  String? _highlightedSection;
  bool _initialFocusApplied = false;

  /// The curve while a slider is dragged. Handed to the provider on
  /// [Slider.onChangeEnd] only: a commit per drag frame would write
  /// SharedPreferences ~60 times a second.
  AutoZoomCurve? _autoZoomDraft;

  @override
  void initState() {
    super.initState();
    _settings = context.read<AppSettingsProvider>();
    _protomapsUrlController =
        TextEditingController(text: _settings.protomapsUrl);
    _protomapsUrlFocus.addListener(() {
      if (!_protomapsUrlFocus.hasFocus) _commitProtomapsUrl();
    });
    _scheduleInitialSectionFocus();
  }

  /// Stores the typed archive URL on submit, on leaving the field and on leaving
  /// the screen. Not per keystroke: every write makes all map surfaces open the
  /// archive at the half-typed URL.
  void _commitProtomapsUrl() {
    final url = _protomapsUrlController.text;
    if (url != _settings.protomapsUrl) _settings.setProtomapsUrl(url);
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
    // The screen may be left from inside the field, with the URL uncommitted.
    _commitProtomapsUrl();
    _protomapsUrlFocus.dispose();
    _protomapsUrlController.dispose();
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
          l10n.generalAppSettings_sectionMapTitle,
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
                    _buildMapProviderSection(context, settingsProvider),
                    const SizedBox(height: 8),
                    _buildCacheSettingsSection(context, settingsProvider),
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

  /// Map style picker for one app mode; like the app theme, light and dark are
  /// picked separately.
  Widget _buildMapStylePicker(
    BuildContext context,
    AppSettingsProvider provider,
    Brightness brightness,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final isDark = brightness == Brightness.dark;
    final selected = provider.mapStyleFor(brightness);

    String styleName(MapStyleType style) => switch (style) {
          MapStyleType.karto => l10n.mapStyle_karto,
          MapStyleType.positron => l10n.mapStyle_positron,
          MapStyleType.blueprint => l10n.mapStyle_blueprint,
          MapStyleType.eightBitNight => l10n.mapStyle_eightBitNight,
          MapStyleType.darkMatter => l10n.mapStyle_darkMatter,
          MapStyleType.voyager => l10n.mapStyle_voyager,
          MapStyleType.sepia => l10n.mapStyle_sepia,
          MapStyleType.custom => l10n.mapStyle_custom,
        };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(isDark ? l10n.theme_forDarkMode : l10n.theme_forLightMode,
                style: theme.textTheme.titleSmall),
            if (theme.brightness == brightness) ...[
              const SizedBox(width: 8),
              Text('· ${l10n.theme_activeNow}',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.primary)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<MapStyleType>(
          isExpanded: true,
          initialValue: selected,
          items: MapThemes.stylesFor(brightness).map((style) {
            return DropdownMenuItem<MapStyleType>(
              value: style,
              child: Text(styleName(style), maxLines: 1, overflow: TextOverflow.ellipsis),
            );
          }).toList(),
          onChanged: (MapStyleType? newStyle) {
            if (newStyle != null) provider.setMapStyle(newStyle, brightness);
          },
        ),
        if (selected == MapStyleType.custom) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        CustomMapThemeEditorScreen(brightness: brightness),
                  ),
                );
              },
              icon: const Icon(Icons.map_outlined),
              label: Text(l10n.customTheme_editMapColors),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMapProviderSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final useProtomaps = provider.mapProviderType == MapProviderType.protomaps;


    return _wrapSectionCard(
      sectionId: MapSettingsScreen.mapProviderSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.generalAppSettings_mapProviderTitle,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.generalAppSettings_mapProviderDesc,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              RadioGroup<MapProviderType>(
                groupValue: provider.mapProviderType,
                onChanged: (MapProviderType? value) {
                  if (value != null) provider.setMapProviderType(value);
                },
                child: Column(
                  children: [
                    RadioListTile<MapProviderType>(
                      title: Text(l10n.unit_mapProviderOsm),
                      value: MapProviderType.osm,
                    ),
                    RadioListTile<MapProviderType>(
                      title: Text(l10n.unit_mapProviderProtomaps),
                      value: MapProviderType.protomaps,
                    ),
                  ],
                ),
              ),
              if (provider.mapProviderType == MapProviderType.protomaps)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: TextFormField(
                    controller: _protomapsUrlController,
                    focusNode: _protomapsUrlFocus,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.done,
                    decoration: InputDecoration(
                      labelText: l10n.unit_mapProviderProtomapsUrl,
                      hintText: l10n.unit_mapProviderProtomapsUrlHint,
                    ),
                    onFieldSubmitted: (_) => _commitProtomapsUrl(),
                  ),
                ),
              if (useProtomaps) ...[
                const Divider(height: 24),
                Text(
                  l10n.generalAppSettings_mapStyleTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.generalAppSettings_mapStyleDesc,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                _buildMapStylePicker(context, provider, Brightness.light),
                const SizedBox(height: 16),
                _buildMapStylePicker(context, provider, Brightness.dark),
                const SizedBox(height: 16),
                Text(
                  l10n.generalAppSettings_mapLabelSizeTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.generalAppSettings_mapLabelSizeDesc,
                  style: theme.textTheme.bodySmall,
                ),
                Slider(
                  value: provider.mapLabelFontSize,
                  min: kMapLabelFontSizeMin,
                  max: kMapLabelFontSizeMax,
                  divisions: 15,
                  label:
                      '${(provider.mapLabelFontSize * 100).toStringAsFixed(0)}%',
                  onChanged: (value) {
                    provider.setMapLabelFontSize(value);
                  },
                ),
              ],
              const Divider(height: 24),
              Text(
                l10n.map_chargePointsLimitTitle,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.map_chargePointsLimitDesc,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: provider.chargePointMapLimit,
                items: [
                  for (final limit in chargePointMapLimitOptions)
                    DropdownMenuItem<int>(value: limit, child: Text('$limit')),
                ],
                onChanged: (int? newLimit) {
                  if (newLimit != null) {
                    provider.setChargePointMapLimit(newLimit);
                  }
                },
              ),
              const Divider(height: 24),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  l10n.map_autoZoomTitle,
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  l10n.map_autoZoomDesc,
                  style: theme.textTheme.bodySmall,
                ),
                value: provider.mapAutoZoom,
                onChanged: (enabled) {
                  setState(() => _autoZoomDraft = null);
                  provider.setMapAutoZoom(enabled);
                },
              ),
              if (provider.mapAutoZoom)
                ..._buildAutoZoomStops(context, provider, l10n),
              const Divider(height: 24),
              Text(
                l10n.map_buttonVisibilityTitle,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                l10n.map_buttonVisibilityDesc,
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              ..._buildMapButtonCheckboxes(context, provider, l10n),
            ],
          ),
        ),
      ),
    );
  }

  /// A slider with an icon; the two per stop are otherwise indistinguishable.
  Widget _labelledSlider({required IconData icon, required Slider slider}) {
    return Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 8),
        Expanded(child: slider),
      ],
    );
  }

  /// Editor for the auto-zoom breakpoints: one row per stop with its speed and
  /// zoom. The first stop is the standstill and keeps its speed; the others are
  /// bounded by their neighbours ([AutoZoomCurve.speedRangeAt]), so the curve
  /// stays in order.
  List<Widget> _buildAutoZoomStops(
    BuildContext context,
    AppSettingsProvider provider,
    AppLocalizations l10n,
  ) {
    final theme = Theme.of(context);
    final curve = _autoZoomDraft ?? provider.autoZoomCurve;

    void edit(int index, {double? speedKmh, double? zoom}) {
      setState(() => _autoZoomDraft =
          curve.withStop(index, speedKmh: speedKmh, zoom: zoom));
    }

    void commit() {
      final draft = _autoZoomDraft;
      setState(() => _autoZoomDraft = null);
      if (draft != null) provider.setAutoZoomCurve(draft);
    }

    final rows = <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(
          l10n.map_autoZoomStopsDesc,
          style: theme.textTheme.bodySmall,
        ),
      ),
    ];

    for (var i = 0; i < curve.stops.length; i++) {
      final stop = curve.stops[i];
      final (minSpeed, maxSpeed) = curve.speedRangeAt(i);
      final speedLabel = i == 0
          ? l10n.map_autoZoomStanding
          : i == curve.stops.length - 1
              ? l10n.map_autoZoomFromSpeed(
                  provider.formatSpeed(l10n, stop.speedKmh))
              : provider.formatSpeed(l10n, stop.speedKmh);

      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(speedLabel, style: theme.textTheme.titleSmall),
            ),
            Text(
              l10n.map_autoZoomLevel(stop.zoom.toStringAsFixed(1)),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ));
      if (i > 0 && maxSpeed > minSpeed) {
        rows.add(_labelledSlider(
          icon: Icons.speed,
          slider: Slider(
            value: stop.speedKmh.clamp(minSpeed, maxSpeed),
            min: minSpeed,
            max: maxSpeed,
            divisions: ((maxSpeed - minSpeed) / 5).round().clamp(1, 100),
            label: provider.formatSpeed(l10n, stop.speedKmh),
            onChanged: (value) => edit(i, speedKmh: value),
            onChangeEnd: (_) => commit(),
          ),
        ));
      }
      rows.add(_labelledSlider(
        icon: Icons.zoom_in,
        slider: Slider(
          value: stop.zoom.clamp(AutoZoomCurve.minZoom, AutoZoomCurve.maxZoom),
          min: AutoZoomCurve.minZoom,
          max: AutoZoomCurve.maxZoom,
          divisions:
              ((AutoZoomCurve.maxZoom - AutoZoomCurve.minZoom) / 0.5).round(),
          label: l10n.map_autoZoomLevel(stop.zoom.toStringAsFixed(1)),
          onChanged: (value) => edit(i, zoom: value),
          onChangeEnd: (_) => commit(),
        ),
      ));
    }

    rows.add(Align(
      alignment: AlignmentDirectional.centerEnd,
      child: TextButton.icon(
        onPressed: () {
          setState(() => _autoZoomDraft = null);
          provider.resetAutoZoomCurve();
        },
        icon: const Icon(Icons.restart_alt),
        label: Text(l10n.map_autoZoomReset),
      ),
    ));
    return rows;
  }

  List<Widget> _buildMapButtonCheckboxes(
    BuildContext context,
    AppSettingsProvider provider,
    AppLocalizations l10n,
  ) {
    String buttonLabel(MapButton btn) => switch (btn) {
          MapButton.chargePoints => l10n.map_chargePoints,
          MapButton.tripList => l10n.tripList_title,
          MapButton.route => l10n.map_navigateToVehicle,
          MapButton.trackVehicle => l10n.map_trackVehicle,
          MapButton.trackPhone => l10n.map_startPhoneTracking,
          MapButton.recenter => l10n.map_recenter,
        };

    return MapButton.values.map((btn) {
      final visible = provider.visibleMapButtons.contains(btn);
      return CheckboxListTile(
        dense: true,
        title: Text(buttonLabel(btn)),
        value: visible,
        onChanged: (checked) {
          final updated = Set<MapButton>.from(provider.visibleMapButtons);
          if (checked == true) {
            updated.add(btn);
          } else {
            updated.remove(btn);
          }
          provider.setVisibleMapButtons(updated);
        },
      );
    }).toList();
  }

  Widget _buildCacheSettingsSection(
      BuildContext context, AppSettingsProvider provider) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return _wrapSectionCard(
      sectionId: MapSettingsScreen.cacheSection,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.map_clearCache,
                style: theme.textTheme.titleLarge
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.map_clearCacheDescription,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (BuildContext context) {
                        return AlertDialog(
                          title: Text(l10n.map_clearCacheConfirmTitle),
                          content: Text(l10n.map_clearCacheConfirmMessage),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              child: Text(l10n.notifications_clearAll),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: Text(l10n.serverSettings_cancel),
                            ),
                          ],
                        );
                      },
                    );

                    if (confirm == true) {
                      try {
                        await CacheService.clearAllMapCaches();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(l10n.map_clearCacheSuccess)),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(AppLocalizations.of(context)!.map_cacheClearError('$e')),
                          ),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l10n.map_clearCache),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
