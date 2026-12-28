/// Controls shared by the layout-editor dialogs: an icon picker row and a
/// labelled slider.
library;
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_shared.dart';

import 'package:ovms_connect/l10n/app_localizations.dart';

class IconPickerTile extends StatelessWidget {
  final String label;
  final String? iconHex;
  final VoidCallback onTap;

  const IconPickerTile(
      {super.key, required this.label, this.iconHex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final displayIcon = iconDataFromHex(iconHex);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: IconTheme(
        data: const IconThemeData(size: 32),
        child: displayIcon ?? const Icon(Icons.add_photo_alternate_outlined),
      ),
      title: Text(label),
      subtitle: Text(AppLocalizations.of(context)!.layoutEditor_iconSubtitle),
      onTap: onTap,
    );
  }
}

class SliderControl extends StatelessWidget {
  final String label;
  final String displayValue;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;

  const SliderControl({
    super.key,
    required this.label,
    required this.displayValue,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: $displayValue',
            style: Theme.of(context).textTheme.bodyMedium),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: displayValue,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
