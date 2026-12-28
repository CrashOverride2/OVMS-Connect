import 'package:material_ui/material_ui.dart';
import '../../core/models/preconditioning_models.dart';
import '../../core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class ScheduleCopyDialog extends StatefulWidget {
  final List<ScheduleEntry> currentSchedules;

  const ScheduleCopyDialog({
    super.key,
    required this.currentSchedules,
  });

  @override
  State<ScheduleCopyDialog> createState() => _ScheduleCopyDialogState();
}

class _ScheduleCopyDialogState extends State<ScheduleCopyDialog> {
  String? _sourceDay;
  final Set<String> _targetDays = {};

  static const List<String> _daysOfWeek = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final daysWithSchedules = widget.currentSchedules
        .where((s) => s.timeSlots.isNotEmpty)
        .map((s) => s.day)
        .toList();

    if (daysWithSchedules.isEmpty) {
      return AlertDialog(
        title: Text(l10n.precond_copySchedule),
        content: Text(l10n.precond_noSchedulesToCopy),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.precond_ok),
          ),
        ],
      );
    }

    final availableTargetDays = _sourceDay != null
        ? _daysOfWeek.where((d) => d != _sourceDay).toList()
        : <String>[];

    return AlertDialog(
      title: Text(l10n.precond_copySchedule),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.precond_selectSourceDay,
              style: theme.textTheme.titleSmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _sourceDay,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                prefixIcon: Icon(Icons.source, color: AppColors.accentPrimary),
              ),
              hint: Text(l10n.precond_chooseDay),
              // Day name only when selected, to avoid overflow.
              selectedItemBuilder: (context) {
                return daysWithSchedules.map((day) {
                  return Text(
                    _getDayLocalizedName(day, l10n),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                }).toList();
              },
              items: daysWithSchedules.map((day) {
                final schedule = widget.currentSchedules.firstWhere(
                  (s) => s.day == day,
                );
                return DropdownMenuItem(
                  value: day,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _getDayLocalizedName(day, l10n),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        schedule.timeSlots.map((slot) {
                          if (slot.duration != null) {
                            return '${slot.time} (${slot.duration} min)';
                          }
                          return slot.time;
                        }).join(', '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.accentPrimary,
                          fontFamily: 'RobotoMono',
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (value) {
                setState(() {
                  _sourceDay = value;
                  _targetDays.clear();
                });
              },
            ),
            if (_sourceDay != null) ...[
              const SizedBox(height: 24),
              Text(
                l10n.precond_selectTargetDays,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.textTertiary.withValues(alpha: 0.3)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    children: availableTargetDays.map((day) {
                      return CheckboxListTile(
                        title: Text(_getDayLocalizedName(day, l10n)),
                        value: _targetDays.contains(day),
                        activeColor: AppColors.accentPrimary,
                        onChanged: (checked) {
                          setState(() {
                            if (checked == true) {
                              _targetDays.add(day);
                            } else {
                              _targetDays.remove(day);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _targetDays.clear();
                      });
                    },
                    child: Text(l10n.precond_clearSelection),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _targetDays.clear();
                        _targetDays.addAll(availableTargetDays);
                      });
                    },
                    child: Text(l10n.precond_selectAll),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.precond_cancel),
        ),
        TextButton(
          onPressed: _sourceDay != null && _targetDays.isNotEmpty
              ? () {
                  Navigator.pop(context, {
                    'source': _sourceDay!,
                    'targets': _targetDays.toList(),
                  });
                }
              : null,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.accentPrimary,
          ),
          child: Text(l10n.precond_copy),
        ),
      ],
    );
  }

  String _getDayLocalizedName(String day, AppLocalizations l10n) {
    switch (day) {
      case 'Monday':
        return l10n.precond_day_mon;
      case 'Tuesday':
        return l10n.precond_day_tue;
      case 'Wednesday':
        return l10n.precond_day_wed;
      case 'Thursday':
        return l10n.precond_day_thu;
      case 'Friday':
        return l10n.precond_day_fri;
      case 'Saturday':
        return l10n.precond_day_sat;
      case 'Sunday':
        return l10n.precond_day_sun;
      default:
        return day;
    }
  }
}
