import 'package:material_ui/material_ui.dart';

/// Hex string of [color], #AARRGGBB by default to preserve alpha.
String colorToHex(Color color,
    {bool leadingHash = true, bool includeAlpha = true}) {
  final int value =
      includeAlpha ? color.toARGB32() : color.toARGB32() & 0x00FFFFFF;
  final hex =
      value.toRadixString(16).padLeft(includeAlpha ? 8 : 6, '0').toUpperCase();
  return leadingHash ? '#$hex' : hex;
}

/// Parses #RRGGBB, #AARRGGBB or 0xAARRGGBB into a [Color]; null when unreadable.
Color? colorFromHex(String? hexString) {
  if (hexString == null || hexString.isEmpty) return null;
  var cleaned = hexString.replaceFirst('#', '');
  if (cleaned.toLowerCase().startsWith('0x')) {
    cleaned = cleaned.substring(2);
  }
  if (cleaned.length == 6) {
    cleaned = 'FF$cleaned';
  }
  if (cleaned.length != 8) return null;
  final int? value = int.tryParse(cleaned, radix: 16);
  if (value == null) return null;
  return Color(value);
}
