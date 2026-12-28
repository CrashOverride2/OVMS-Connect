import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/theme/app_palette.dart';

/// Keeps [AppColors] pointed at the palette of the theme currently rendered.
///
/// Belongs in the `builder:` of the `MaterialApp`, i.e. above the navigator, so
/// the palette is current before any screen builds, also after an OS day/night
/// switch.
class AppPaletteScope extends StatelessWidget {
  const AppPaletteScope({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<AppPalette>();
    if (palette != null) AppColors.applyGlobal(palette);
    return child ?? const SizedBox.shrink();
  }
}
