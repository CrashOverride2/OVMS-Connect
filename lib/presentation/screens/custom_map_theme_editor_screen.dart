import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/custom_theme_colors.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/color_picker_tile.dart';

/// Editor for the custom map theme of one [brightness]; the pair exists for
/// the reason given on [CustomAppThemeEditorScreen].
class CustomMapThemeEditorScreen extends StatefulWidget {
  const CustomMapThemeEditorScreen({super.key, required this.brightness});

  final Brightness brightness;

  @override
  State<CustomMapThemeEditorScreen> createState() => _CustomMapThemeEditorScreenState();
}

class _CustomMapThemeEditorScreenState extends State<CustomMapThemeEditorScreen> {
  late CustomMapThemeColors _colors;

  @override
  void initState() {
    super.initState();
    _colors = context
        .read<AppSettingsProvider>()
        .customMapThemeColorsFor(widget.brightness);
  }

  void _updateColor(CustomMapThemeColors Function(CustomMapThemeColors) update) {
    setState(() {
      _colors = update(_colors);
    });
    context
        .read<AppSettingsProvider>()
        .setCustomMapThemeColors(_colors, widget.brightness);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final modeLabel = widget.brightness == Brightness.dark
        ? l10n.themeMode_dark
        : l10n.themeMode_light;

    return Scaffold(
      appBar: AppBar(
        title: Text('${l10n.customTheme_mapEditorTitle} — $modeLabel',
            style: theme.appBarTheme.titleTextStyle),
      ),
      body: ListView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(8)),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.customTheme_mapBackgrounds, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_mapBackground,
                    color: _colors.background,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(background: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapWater,
                    color: _colors.water,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(water: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapLanduse,
                    color: _colors.landuse,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(landuse: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapNatural,
                    color: _colors.natural,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(natural: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapBuildings,
                    color: _colors.buildings,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(buildings: c)),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.customTheme_mapRoads, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_mapMinorRoads,
                    color: _colors.minorRoads,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(minorRoads: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapMajorRoads,
                    color: _colors.majorRoads,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(majorRoads: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapBoundaries,
                    color: _colors.boundaries,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(boundaries: c)),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.customTheme_mapLabels, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_mapRoadLabels,
                    color: _colors.roadLabels,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(roadLabels: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapPlaceLabels,
                    color: _colors.placeLabels,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(placeLabels: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_mapCountryLabels,
                    color: _colors.countryLabels,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(countryLabels: c)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              onPressed: _resetToDefaults,
              icon: const Icon(Icons.restore),
              label: Text(l10n.customTheme_resetToDefaults),
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _resetToDefaults() {
    setState(() {
      _colors = CustomMapThemeColors.defaultsFor(widget.brightness);
    });
    context
        .read<AppSettingsProvider>()
        .setCustomMapThemeColors(_colors, widget.brightness);
  }
}
