import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../core/models/preconditioning_models.dart';
import '../../core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class ScheduleEditorDialog extends StatefulWidget {
  final String day;
  final List<TimeSlot> currentTimeSlots;

  const ScheduleEditorDialog({
    super.key,
    required this.day,
    required this.currentTimeSlots,
  });

  @override
  State<ScheduleEditorDialog> createState() => _ScheduleEditorDialogState();
}

class _ScheduleEditorDialogState extends State<ScheduleEditorDialog> {
  late List<TimeSlot> _timeSlots;

  @override
  void initState() {
    super.initState();
    _timeSlots = List.from(widget.currentTimeSlots);
  }

  Future<void> _addTimeSlot() async {
    final l10n = AppLocalizations.of(context)!;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: l10n.precond_selectTime,
    );

    if (time != null) {
      final timeString = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

      if (_timeSlots.any((ts) => ts.time == timeString)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_timeExists),
              backgroundColor: AppColors.warning,
            ),
          );
        }
        return;
      }

      final duration = await _showDurationDialog(timeString);

      if (duration != null) {
        setState(() {
          _timeSlots.add(TimeSlot(time: timeString, duration: duration));
          _timeSlots.sort((a, b) => a.time.compareTo(b.time));
        });
      }
    }
  }

  Future<int?> _showDurationDialog(String time) async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: '10');
    int? duration;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.precond_setDuration),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.precond_timeSlot(time),
              style: TextStyle(
                color: AppColors.accentPrimary,
                fontFamily: 'RobotoMono',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: InputDecoration(
                labelText: l10n.precond_durationMinutes,
                suffixText: l10n.precond_minutes,
                border: const OutlineInputBorder(),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.precond_cancel),
          ),
          TextButton(
            onPressed: () {
              final value = int.tryParse(controller.text);
              if (value != null && value > 0) {
                duration = value;
                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.precond_invalidDuration),
                    backgroundColor: AppColors.danger,
                  ),
                );
              }
            },
            child: Text(l10n.precond_ok),
          ),
        ],
      ),
    );

    controller.dispose();
    return duration;
  }

  Future<void> _editTimeSlot(int index) async {
    final l10n = AppLocalizations.of(context)!;
    final slot = _timeSlots[index];

    final timeParts = slot.time.split(':');
    final currentTime = TimeOfDay(
      hour: int.parse(timeParts[0]),
      minute: int.parse(timeParts[1]),
    );

    final time = await showTimePicker(
      context: context,
      initialTime: currentTime,
      helpText: l10n.precond_selectTime,
    );

    if (time != null) {
      final timeString = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

      if (_timeSlots.any((ts) => ts.time == timeString && ts != slot)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_timeExists),
              backgroundColor: AppColors.warning,
            ),
          );
        }
        return;
      }

      final duration = await _showDurationDialog(timeString);

      if (duration != null) {
        setState(() {
          _timeSlots[index] = TimeSlot(time: timeString, duration: duration);
          _timeSlots.sort((a, b) => a.time.compareTo(b.time));
        });
      }
    }
  }

  void _removeTimeSlot(int index) {
    setState(() {
      _timeSlots.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Text(l10n.precond_editSchedule),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.day,
              style: theme.textTheme.titleMedium?.copyWith(
                color: AppColors.accentPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            if (_timeSlots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24.0),
                child: Center(
                  child: Text(
                    l10n.precond_noTimes,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textTertiary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _timeSlots.length,
                  itemBuilder: (context, index) {
                    final slot = _timeSlots[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8.0),
                      child: ListTile(
                        leading: Icon(
                          Icons.access_time,
                          color: AppColors.accentPrimary,
                        ),
                        title: Text(
                          slot.time,
                          style: const TextStyle(
                            fontFamily: 'RobotoMono',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          l10n.precond_durationValue(slot.duration ?? 10),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              iconSize: 20,
                              onPressed: () => _editTimeSlot(index),
                              tooltip: l10n.precond_edit,
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              iconSize: 20,
                              color: AppColors.danger.withValues(alpha: 0.8),
                              onPressed: () => _removeTimeSlot(index),
                              tooltip: l10n.precond_delete,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            Center(
              child: OutlinedButton.icon(
                onPressed: _addTimeSlot,
                icon: const Icon(Icons.add),
                label: Text(l10n.precond_addTime),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accentPrimary,
                  side: BorderSide(color: AppColors.accentPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.precond_cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _timeSlots),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.accentPrimary,
          ),
          child: Text(l10n.precond_save),
        ),
      ],
    );
  }
}
