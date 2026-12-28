import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/custom_theme_colors.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/color_picker_tile.dart';

/// Editor for the custom app theme of one [brightness]. Light and dark are
/// separate, so "Custom" works in either mode and in automatic switching.
class CustomAppThemeEditorScreen extends StatefulWidget {
  const CustomAppThemeEditorScreen({super.key, required this.brightness});

  final Brightness brightness;

  @override
  State<CustomAppThemeEditorScreen> createState() => _CustomAppThemeEditorScreenState();
}

class _CustomAppThemeEditorScreenState extends State<CustomAppThemeEditorScreen> {
  late CustomAppThemeColors _colors;

  @override
  void initState() {
    super.initState();
    _colors = context
        .read<AppSettingsProvider>()
        .customAppThemeColorsFor(widget.brightness);
  }

  void _updateColor(CustomAppThemeColors Function(CustomAppThemeColors) update) {
    setState(() {
      _colors = update(_colors);
    });
    context
        .read<AppSettingsProvider>()
        .setCustomAppThemeColors(_colors, widget.brightness);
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
        title: Text('${l10n.customTheme_appEditorTitle} — $modeLabel',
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
                  Text(l10n.customTheme_mainColors, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_primary,
                    color: _colors.primary,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(primary: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_secondary,
                    color: _colors.secondary,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(secondary: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_accentHighlight,
                    color: _colors.accentHighlight,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(accentHighlight: c)),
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
                  Text(l10n.customTheme_statusColors, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  Text(l10n.customTheme_statusColorsDesc, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_success,
                    color: _colors.success,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(success: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_warning,
                    color: _colors.warning,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(warning: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_error,
                    color: _colors.error,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(error: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_info,
                    color: _colors.info,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(info: c)),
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
                  Text(l10n.customTheme_backgrounds, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_scaffoldBackground,
                    color: _colors.scaffoldBackground,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(scaffoldBackground: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_surface,
                    color: _colors.surface,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(surface: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_appBarBackground,
                    color: _colors.appBarBackground,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(appBarBackground: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_cardBackground,
                    color: _colors.cardBackground,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(cardBackground: c)),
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
                  Text(l10n.customTheme_textColors, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_onPrimary,
                    color: _colors.onPrimary,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(onPrimary: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_onSecondary,
                    color: _colors.onSecondary,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(onSecondary: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_onSurface,
                    color: _colors.onSurface,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(onSurface: c)),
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
                  Text(l10n.customTheme_navigation, style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary)),
                  const SizedBox(height: 8),
                  ColorPickerTile(
                    label: l10n.customTheme_bottomNavSelected,
                    color: _colors.bottomNavSelected,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(bottomNavSelected: c)),
                  ),
                  ColorPickerTile(
                    label: l10n.customTheme_bottomNavUnselected,
                    color: _colors.bottomNavUnselected,
                    onColorChanged: (c) => _updateColor((colors) => colors.copyWith(bottomNavUnselected: c)),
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
      _colors = CustomAppThemeColors.defaultsFor(widget.brightness);
    });
    context
        .read<AppSettingsProvider>()
        .setCustomAppThemeColors(_colors, widget.brightness);
  }
}
