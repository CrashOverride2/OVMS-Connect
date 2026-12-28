/// Edits one wheel's pressure/temperature read-out on the vehicle image.
library;
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_shared.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/layout_editor/layout_editor_controls.dart';

class TyreDataEditorDialog extends StatefulWidget {
  final TyreDataPoint? tyreDataPoint;
  final Function(TyreDataPoint) onSave;
  final Function(String) onRemove;
  final bool allowRemove;

  const TyreDataEditorDialog(
      {super.key,
      this.tyreDataPoint,
      required this.onSave,
      required this.onRemove,
      this.allowRemove = true});

  @override
  State<TyreDataEditorDialog> createState() => _TyreDataEditorDialogState();
}

class _TyreDataEditorDialogState extends State<TyreDataEditorDialog> {
  late int _selectedTyreIndex;
  late double _widthPercent;
  late double _heightPercent;
  late double _fontSize;
  Map<int, String> _tyreLabels(AppLocalizations l10n) => {
        0: l10n.layoutEditor_tyreFrontLeft,
        1: l10n.layoutEditor_tyreFrontRight,
        2: l10n.layoutEditor_tyreRearLeft,
        3: l10n.layoutEditor_tyreRearRight,
      };

  @override
  void initState() {
    super.initState();
    _selectedTyreIndex = widget.tyreDataPoint?.tyreIndex ?? 0;
    _widthPercent =
        widget.tyreDataPoint?.widthPercent ?? defaultTyreWidthPercent;
    _heightPercent =
        widget.tyreDataPoint?.heightPercent ?? defaultTyreHeightPercent;
    _fontSize = widget.tyreDataPoint?.fontSize ?? 10.0;
  }

  void _submit() {
    final newPoint = TyreDataPoint(
      id: widget.tyreDataPoint?.id,
      xPercent: widget.tyreDataPoint?.xPercent ?? 0.5,
      yPercent: widget.tyreDataPoint?.yPercent ?? 0.5,
      tyreIndex: _selectedTyreIndex,
      widthPercent: _widthPercent,
      heightPercent: _heightPercent,
      fontSize: _fontSize,
    );
    widget.onSave(newPoint);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tyreLabels = _tyreLabels(l10n);
    return AlertDialog(
      title: Text(l10n.layoutEditor_editTyreData),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.layoutEditor_selectTyre,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _selectedTyreIndex,
                items: tyreLabels.entries.map((entry) {
                  return DropdownMenuItem<int>(
                    value: entry.key,
                    child: Text(entry.value, maxLines: 1, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (newValue) {
                  if (newValue != null) {
                    setState(() {
                      _selectedTyreIndex = newValue;
                    });
                  }
                },
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              SliderControl(
                label: l10n.layoutEditor_width,
                value: _widthPercent,
                min: 0.08,
                max: 0.35,
                divisions: 9,
                displayValue: '${(_widthPercent * 100).toStringAsFixed(0)}%',
                onChanged: (val) => setState(() => _widthPercent = val),
              ),
              const SizedBox(height: 8),
              SliderControl(
                label: l10n.layoutEditor_height,
                value: _heightPercent,
                min: 0.05,
                max: 0.25,
                divisions: 10,
                displayValue: '${(_heightPercent * 100).toStringAsFixed(0)}%',
                onChanged: (val) => setState(() => _heightPercent = val),
              ),
              const SizedBox(height: 8),
              SliderControl(
                label: l10n.layoutEditor_fontSize,
                value: _fontSize,
                min: 6.0,
                max: 16.0,
                divisions: 10,
                displayValue: _fontSize.toStringAsFixed(0),
                onChanged: (val) => setState(() => _fontSize = val),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        if (widget.tyreDataPoint != null && widget.allowRemove)
          TextButton(
            onPressed: () {
              widget.onRemove(widget.tyreDataPoint!.id);
              Navigator.of(context).pop();
            },
            child: Text(l10n.layoutEditor_remove,
                style: TextStyle(color: AppColors.danger)),
          ),
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.serverSettings_cancel)),
        ElevatedButton(
            onPressed: _submit, child: Text(l10n.vehicleManagement_save)),
      ],
    );
  }
}
