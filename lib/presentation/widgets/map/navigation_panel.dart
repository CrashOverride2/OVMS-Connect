import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/models/route_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

class NavigationPanel extends StatelessWidget {
  final RouteManeuver currentManeuver;
  final double distanceToNextM;
  final double totalRemainingM;
  final double remainingTimeS;
  final bool isRerouting;
  final VoidCallback onStop;

  const NavigationPanel({
    super.key,
    required this.currentManeuver,
    required this.distanceToNextM,
    required this.totalRemainingM,
    required this.remainingTimeS,
    required this.isRerouting,
    required this.onStop,
  });

  static IconData _iconForType(int type) => switch (type) {
        1 || 2 || 3 => Icons.navigation_rounded,
        4 || 5 || 6 => Icons.flag_rounded,
        9 => Icons.turn_slight_right,
        10 => Icons.turn_right,
        11 => Icons.turn_sharp_right,
        12 => Icons.u_turn_right,
        13 => Icons.u_turn_left,
        14 => Icons.turn_sharp_left,
        15 => Icons.turn_left,
        16 => Icons.turn_slight_left,
        17 || 22 => Icons.arrow_upward_rounded,
        18 || 20 => Icons.turn_right,   // RampRight / ExitRight
        19 || 21 => Icons.turn_left,    // RampLeft / ExitLeft
        23 => Icons.turn_slight_right,  // StayRight
        24 => Icons.turn_slight_left,   // StayLeft
        25 => Icons.call_merge,         // Merge
        26 || 27 => Icons.roundabout_right, // RoundaboutEnter / RoundaboutExit
        28 || 29 => Icons.directions_boat_rounded, // FerryEnter / FerryExit
        _ => Icons.arrow_upward_rounded,
      };

  bool get _isArrived =>
      currentManeuver.type == 4 ||
      currentManeuver.type == 5 ||
      currentManeuver.type == 6;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      color: theme.colorScheme.surface.withValues(alpha: 0.95),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: isRerouting
            ? _buildRerouting(l10n, theme)
            : _buildInstruction(context, l10n, theme),
      ),
    );
  }

  Widget _buildRerouting(AppLocalizations l10n, ThemeData theme) => Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
                strokeWidth: 2.5, color: theme.colorScheme.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.nav_rerouting,
              style:
                  TextStyle(color: theme.colorScheme.onSurface, fontSize: 16),
            ),
          ),
          _stopButton(theme, l10n),
        ],
      );

  Widget _buildInstruction(
      BuildContext context, AppLocalizations l10n, ThemeData theme) {
    final settings = context.watch<AppSettingsProvider>();

    final detailParts = <String>[
      settings.formatNavDistance(l10n, distanceToNextM),
      '${settings.formatNavDistance(l10n, totalRemainingM)} ${l10n.nav_remaining}',
    ];
    if (remainingTimeS > 0) {
      final eta = DateTime.now().add(Duration(seconds: remainingTimeS.round()));
      final locale = Localizations.localeOf(context).toString();
      detailParts.add(DateFormat.jm(locale).format(eta));
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          _iconForType(currentManeuver.type),
          color:
              _isArrived ? AppColors.success : theme.colorScheme.primary,
          size: 40,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                currentManeuver.instruction,
                style: TextStyle(
                  color: theme.colorScheme.onSurface,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (!_isArrived) ...[
                const SizedBox(height: 2),
                Text(
                  detailParts.join('  ·  '),
                  style: TextStyle(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        _stopButton(theme, l10n),
      ],
    );
  }

  Widget _stopButton(ThemeData theme, AppLocalizations l10n) => Semantics(
        button: true,
        label: l10n.a11y_stopNavigation,
        child: InkWell(
          onTap: onStop,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Icon(Icons.close_rounded,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                size: 22),
          ),
        ),
      );
}
