import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// Shows a color swatch and opens the color picker dialog on tap.
class ColorPickerTile extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onColorChanged;

  const ColorPickerTile({
    super.key,
    required this.label,
    required this.color,
    required this.onColorChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      title: Text(label, style: theme.textTheme.bodyMedium),
      trailing: Semantics(
        button: true,
        label: l10n.a11y_changeColor,
        child: GestureDetector(
          onTap: () => _showColorPicker(context),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showColorPicker(BuildContext context) async {
    final result = await showColorPickerDialog(context, initialColor: color);
    final picked = result?.color;
    if (picked != null) onColorChanged(picked);
  }
}

/// What [showColorPickerDialog] was closed with.
class ColorPickerResult {
  const ColorPickerResult.color(Color this.color);

  /// The default button, offered only when the caller named one.
  const ColorPickerResult.useDefault() : color = null;

  /// The picked color; null means back to the default.
  final Color? color;
}

/// Opens the app's color picker over [initialColor].
///
/// Resolves to the chosen color, to [ColorPickerResult.useDefault] when that
/// button (shown only with [defaultLabel]) was tapped, or to null when
/// dismissed.
Future<ColorPickerResult?> showColorPickerDialog(
  BuildContext context, {
  required Color initialColor,
  String? defaultLabel,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showDialog<ColorPickerResult>(
    context: context,
    builder: (context) => _ColorPickerDialog(
      initialColor: initialColor,
      defaultLabel: defaultLabel,
      l10n: l10n,
    ),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final String? defaultLabel;
  final AppLocalizations l10n;

  const _ColorPickerDialog({
    required this.initialColor,
    required this.defaultLabel,
    required this.l10n,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  late double _hue;
  late double _saturation;
  late double _value;
  late TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    final hsv = HSVColor.fromColor(widget.initialColor);
    _hue = hsv.hue;
    _saturation = hsv.saturation;
    _value = hsv.value;
    _hexController = TextEditingController(text: _colorToHex(_currentColor));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  Color get _currentColor => HSVColor.fromAHSV(1.0, _hue, _saturation, _value).toColor();

  String _colorToHex(Color color) {
    return '#${(color.r * 255).toInt().toRadixString(16).padLeft(2, '0')}'
            '${(color.g * 255).toInt().toRadixString(16).padLeft(2, '0')}'
            '${(color.b * 255).toInt().toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }

  Color? _hexToColor(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length != 6) return null;
    try {
      final value = int.parse(hex, radix: 16);
      return Color(0xFF000000 | value);
    } catch (_) {
      return null;
    }
  }

  void _updateFromHex(String hex) {
    final color = _hexToColor(hex);
    if (color != null) {
      final hsv = HSVColor.fromColor(color);
      setState(() {
        _hue = hsv.hue;
        _saturation = hsv.saturation;
        _value = hsv.value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.l10n.colorPicker_title),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 50,
              width: double.infinity,
              decoration: BoxDecoration(
                color: _currentColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.onSurface.withValues(alpha: 0.3)),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.l10n.colorPicker_hue, style: theme.textTheme.labelMedium),
            SliderTheme(
              data: SliderThemeData(
                trackHeight: 12,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              ),
              child: Slider(
                value: _hue,
                min: 0,
                max: 360,
                onChanged: (value) {
                  setState(() {
                    _hue = value;
                    _hexController.text = _colorToHex(_currentColor);
                  });
                },
              ),
            ),
            Text(widget.l10n.colorPicker_saturation, style: theme.textTheme.labelMedium),
            Slider(
              value: _saturation,
              min: 0,
              max: 1,
              activeColor: HSVColor.fromAHSV(1.0, _hue, 1.0, 1.0).toColor(),
              onChanged: (value) {
                setState(() {
                  _saturation = value;
                  _hexController.text = _colorToHex(_currentColor);
                });
              },
            ),
            Text(widget.l10n.colorPicker_brightness, style: theme.textTheme.labelMedium),
            Slider(
              value: _value,
              min: 0,
              max: 1,
              activeColor: _currentColor,
              onChanged: (value) {
                setState(() {
                  _value = value;
                  _hexController.text = _colorToHex(_currentColor);
                });
              },
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _hexController,
              decoration: InputDecoration(
                labelText: widget.l10n.colorPicker_hexLabel,
                hintText: '#RRGGBB',
                prefixIcon: const Icon(Icons.tag),
              ),
              onChanged: _updateFromHex,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _PresetColor(color: const Color(0xFF00D9FF), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFFFF00FF), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF39FF14), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFFFFFF00), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFFFF4757), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFFFF6B35), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF1E90FF), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF00CED1), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFFFFFFFF), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF808080), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF000000), onTap: _selectPreset),
                _PresetColor(color: const Color(0xFF1A1A2E), onTap: _selectPreset),
              ],
            ),
          ],
        ),
      ),
      actions: [
        if (widget.defaultLabel != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const ColorPickerResult.useDefault()),
            child: Text(widget.defaultLabel!),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.l10n.serverSettings_cancel),
        ),
        ElevatedButton(
          onPressed: () =>
              Navigator.pop(context, ColorPickerResult.color(_currentColor)),
          child: Text(widget.l10n.colorPicker_select),
        ),
      ],
    );
  }

  void _selectPreset(Color color) {
    final hsv = HSVColor.fromColor(color);
    setState(() {
      _hue = hsv.hue;
      _saturation = hsv.saturation;
      _value = hsv.value;
      _hexController.text = _colorToHex(color);
    });
  }
}

class _PresetColor extends StatelessWidget {
  final Color color;
  final ValueChanged<Color> onTap;

  const _PresetColor({required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: AppLocalizations.of(context)!.a11y_selectColor(
          '#${color.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}'),
      child: GestureDetector(
        onTap: () => onTap(color),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
        ),
      ),
    );
  }
}
