import 'package:material_ui/material_ui.dart';

/// A single glyph from a custom icon font chosen at runtime, drawn with [Text] as
/// [Icon] does. Size and color default to the ambient [IconTheme].
class DynamicIcon extends StatelessWidget {
  final int codePoint;
  final String fontFamily;
  final double? size;
  final Color? color;

  const DynamicIcon({
    super.key,
    required this.codePoint,
    required this.fontFamily,
    this.size,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final double effectiveSize = size ?? iconTheme.size ?? 24.0;
    return SizedBox(
      width: effectiveSize,
      height: effectiveSize,
      child: Center(
        child: Text(
          String.fromCharCode(codePoint),
          style: TextStyle(
            inherit: false,
            fontFamily: fontFamily,
            fontSize: effectiveSize,
            color: color ?? iconTheme.color,
            decoration: TextDecoration.none,
            height: 1.0,
          ),
        ),
      ),
    );
  }
}

/// A [DynamicIcon] for a Material Symbols codepoint stored as hex, with or without
/// `0x`; null when unparsable.
Widget? materialSymbolIconFromHex(String? hexString) {
  if (hexString == null || hexString.isEmpty) return null;

  final normalized = (hexString.startsWith('0x') || hexString.startsWith('0X'))
      ? hexString.substring(2)
      : hexString;

  final codepoint = int.tryParse(normalized, radix: 16);
  if (codepoint == null) return null;

  return DynamicIcon(codePoint: codepoint, fontFamily: 'MaterialSymbols');
}
