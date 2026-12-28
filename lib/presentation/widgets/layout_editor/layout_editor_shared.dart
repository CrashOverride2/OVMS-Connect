/// Constants and helpers shared by the layout-editor dialogs.
library;

import 'package:ovms_connect/core/utils/icon_utils.dart';
import 'package:flutter/widgets.dart';

/// The bundled Material Symbols font the overlay icons are drawn from.
const String customIconFontFamily = 'MaterialSymbols';

/// Starting size of a new tyre read-out, as a fraction of the vehicle image.
const double defaultTyreWidthPercent = 0.17;
const double defaultTyreHeightPercent = 0.07;

/// Renders a codepoint stored as hex (`'e1a4'`) as an icon. Null for a missing
/// or unparseable value: the overlay then renders nothing, not a wrong icon.
Widget? iconDataFromHex(String? hexString,
    {String fontFamily = customIconFontFamily}) {
  if (hexString == null || hexString.isEmpty) return null;
  final normalized = hexString.toLowerCase().replaceFirst('0x', '');
  final codePoint = int.tryParse(normalized, radix: 16);
  if (codePoint == null) return null;
  return DynamicIcon(codePoint: codePoint, fontFamily: fontFamily);
}
