import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/ovms_data_provider.dart';
import '../../../core/services/preconditioning_service.dart';
import '../../../core/models/preconditioning_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../widgets/schedule_editor_dialog.dart';
import '../../widgets/schedule_copy_dialog.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ClimateSchedulerScreen extends StatefulWidget {
  const ClimateSchedulerScreen({super.key});

  @override
  State<ClimateSchedulerScreen> createState() => _ClimateSchedulerScreenState();
}

class _ClimateSchedulerScreenState extends State<ClimateSchedulerScreen> {
  late PreconditioningService _service;
  bool _isLoading = true;
  bool _isSupported = true;
  String? _errorMessage;
  ScheduleStatus? _status;

  /// Whether the one-off hint (day card, copy/clear menu) is up. Decided once
  /// a load has a schedule to point at; until then the hint is not spent.
  bool _showHint = false;
  final GlobalKey _firstDayKey = GlobalKey();
  final GlobalKey _menuKey = GlobalKey();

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
  void initState() {
    super.initState();
    _service = PreconditioningService(context.read<OvmsDataProvider>());
    _checkSupportAndLoadSchedules();
  }

  Future<void> _checkSupportAndLoadSchedules() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final supported = await _service.checkSupport();
    if (!mounted) return;

    if (!supported) {
      setState(() {
        _isSupported = false;
        _isLoading = false;
      });
      return;
    }

    await _loadSchedules();
    await _maybeShowHint();
  }

  /// Recorded as seen when shown, not when dismissed, so killing the app under
  /// the hint does not bring it back.
  Future<void> _maybeShowHint() async {
    if (!mounted || _status == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || _status == null) return;
    if (FeatureHintStore.wasSeen(prefs, FeatureHint.climateScheduler)) return;
    setState(() => _showHint = true);
    await FeatureHintStore.markSeen(prefs, FeatureHint.climateScheduler);
  }

  List<FeatureHintStep> _hintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _firstDayKey,
          title: l10n.precond_title,
          text: l10n.climateHint_day,
        ),
        FeatureHintStep(
          target: _menuKey,
          title: l10n.precond_copySchedule,
          text: l10n.climateHint_menu,
        ),
      ];

  Future<void> _loadSchedules() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final status = await _service.getStatus();
      if (!mounted) return;

      if (status == null) {
        setState(() {
          _errorMessage = AppLocalizations.of(context)!.precond_loadError;
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _status = status;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleEnabled(bool enabled) async {
    final l10n = AppLocalizations.of(context)!;

    setState(() => _isLoading = true);

    final success = enabled ? await _service.enable() : await _service.disable();

    if (success) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(enabled ? l10n.precond_enabled : l10n.precond_disabled),
            backgroundColor: AppColors.success,
          ),
        );
      }
      await _loadSchedules();
    } else {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.precond_toggleError),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  /// Refuses an edit while the module's schedules are unread, and reloads: a
  /// day is written whole, so saving would overwrite times not on screen.
  bool _refuseWithoutList(AppLocalizations l10n) {
    if (_status?.schedulesKnown ?? false) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.precond_loadError),
        backgroundColor: AppColors.danger,
      ),
    );
    unawaited(_loadSchedules());
    return true;
  }

  Future<void> _editSchedule(String day) async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseWithoutList(l10n)) return;

    final currentSchedule = _status?.getScheduleForDay(day);
    final currentTimeSlots = currentSchedule?.timeSlots ?? [];

    final result = await showDialog<List<TimeSlot>>(
      context: context,
      builder: (context) => ScheduleEditorDialog(
        day: _getDayLocalizedName(day, l10n),
        currentTimeSlots: currentTimeSlots,
      ),
    );

    if (result != null && mounted) {
      setState(() => _isLoading = true);

      if (result.isEmpty) {
        final success = await _service.clearSchedule(day.toLowerCase().substring(0, 3));
        if (success) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.precond_clearSuccess),
                backgroundColor: AppColors.success,
              ),
            );
          }
          await _loadSchedules();
        } else {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.precond_clearError),
                backgroundColor: AppColors.danger,
              ),
            );
          }
        }
      } else {
        final success = await _service.setSchedule(
          day.toLowerCase().substring(0, 3),
          result,
        );

        if (success) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.precond_saveSuccess),
                backgroundColor: AppColors.success,
              ),
            );
          }
          await _loadSchedules();
        } else {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(l10n.precond_saveError),
                backgroundColor: AppColors.danger,
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _clearDay(String day) async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.precond_clearConfirmTitle),
        content: Text(l10n.precond_clearConfirmMessage(day)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.precond_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.precond_clearSchedule),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);

      final success = await _service.clearSchedule(day.toLowerCase().substring(0, 3));

      if (success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_clearSuccess),
              backgroundColor: AppColors.success,
            ),
          );
        }
        await _loadSchedules();
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_clearError),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  Future<void> _clearAll() async {
    final l10n = AppLocalizations.of(context)!;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.precond_clearAllConfirmTitle),
        content: Text(l10n.precond_clearAllConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.precond_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(l10n.precond_clearAll),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);

      final success = await _service.clearSchedule('all');

      if (success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_clearSuccess),
              backgroundColor: AppColors.success,
            ),
          );
        }
        await _loadSchedules();
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_clearError),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  Future<void> _copySchedule() async {
    final l10n = AppLocalizations.of(context)!;
    if (_refuseWithoutList(l10n)) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => ScheduleCopyDialog(
        currentSchedules: _status?.schedules ?? [],
      ),
    );

    if (result != null && mounted) {
      final sourceDay = result['source'] as String;
      final targetDays = result['targets'] as List<String>;

      setState(() => _isLoading = true);

      final success = await _service.copySchedule(
        sourceDay.toLowerCase().substring(0, 3),
        targetDays.map((d) => d.toLowerCase().substring(0, 3)).join(','),
      );

      if (success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_copySuccess),
              backgroundColor: AppColors.success,
            ),
          );
        }
        await _loadSchedules();
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(l10n.precond_copyError),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(l10n.precond_title),
        actions: [
          if (_status != null && !_isLoading)
            PopupMenuButton<String>(
              key: _menuKey,
              onSelected: (value) {
                if (value == 'copy') {
                  _copySchedule();
                } else if (value == 'clearAll') {
                  _clearAll();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'copy',
                  child: Row(
                    children: [
                      const Icon(Icons.copy_outlined),
                      const SizedBox(width: 12),
                      Text(l10n.precond_copySchedule),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'clearAll',
                  child: Row(
                    children: [
                      Icon(Icons.delete_sweep_outlined, color: AppColors.danger),
                      const SizedBox(width: 12),
                      Text(l10n.precond_clearAll, style: TextStyle(color: AppColors.danger)),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _buildBody(theme, l10n),
      ),
    );

    // The scaffold is always a child of this stack, with or without a hint.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showHint)
          FeatureHintOverlay(
            steps: _hintSteps(l10n),
            onDismissed: () => setState(() => _showHint = false),
          ),
      ],
    );
  }

  Widget _buildBody(ThemeData theme, AppLocalizations l10n) {
    if (!_isSupported) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.warning_amber_outlined,
                size: 64,
                color: AppColors.warning,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.precond_unsupported,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l10n.precond_unsupportedHint,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textTertiary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (_isLoading && _status == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              l10n.precond_loading,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 64,
                color: AppColors.danger,
              ),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _checkSupportAndLoadSchedules,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.precond_retry),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSchedules,
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.schedule,
                        color: AppColors.accentPrimary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        l10n.precond_schedulerStatus,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.accentPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Switch(
                        value: _status?.enabled ?? false,
                        onChanged: _isLoading ? null : _toggleEnabled,
                        activeTrackColor: AppColors.accentPrimary,
                      ),
                    ],
                  ),
                  if (_status?.enabled == true && _status?.nextScheduled != null) ...[
                    const SizedBox(height: 8),
                    Divider(color: AppColors.textTertiary.withValues(alpha: 0.3)),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.alarm,
                          size: 20,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: '${l10n.precond_nextScheduled} ',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                                TextSpan(
                                  text: _status!.nextScheduled!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          for (final day in _daysOfWeek)
            _buildDayCard(day, theme, l10n, key: day == _daysOfWeek.first ? _firstDayKey : null),
        ],
      ),
    );
  }

  Widget _buildDayCard(String day, ThemeData theme, AppLocalizations l10n,
      {Key? key}) {
    final schedule = _status?.getScheduleForDay(day);
    final hasTimes = schedule != null && schedule.timeSlots.isNotEmpty;

    // E.g. "07:15 (10 min), 08:30 (25 min)".
    String formatTimeSlots() {
      if (schedule == null || schedule.timeSlots.isEmpty) {
        return l10n.precond_noSchedules;
      }
      return schedule.timeSlots.map((slot) {
        if (slot.duration != null) {
          return '${slot.time} (${slot.duration} min)';
        }
        return slot.time;
      }).join(', ');
    }

    return Card(
      key: key,
      margin: const EdgeInsets.only(bottom: 12.0),
      child: Semantics(
        button: true,
        child: InkWell(
        onTap: _isLoading ? null : () => _editSchedule(day),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getDayLocalizedName(day, l10n),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatTimeSlots(),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: hasTimes ? AppColors.accentPrimary : AppColors.textTertiary,
                        fontStyle: hasTimes ? null : FontStyle.italic,
                        fontFamily: hasTimes ? 'RobotoMono' : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasTimes)
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  color: AppColors.danger.withValues(alpha: 0.8),
                  onPressed: _isLoading ? null : () => _clearDay(day),
                  tooltip: l10n.precond_clearDay,
                )
              else
                Icon(
                  Icons.edit_outlined,
                  color: AppColors.textTertiary,
                ),
            ],
          ),
        ),
      ),
      ),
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
