/// The layout editor's optional snap grid and its painter.
///
/// Square cells, [LayoutGrid.columns] across the stage. The stage's aspect is
/// fixed and positions are stored as fractions of it, so a snapped position is
/// on the same line on every device. The last row may be cut off.
library;
import 'package:material_ui/material_ui.dart';

class LayoutGrid {
  const LayoutGrid({this.columns = 40});

  /// Square cells across the stage's width.
  final int columns;

  /// Rows of that cell over a stage with [aspectRatio] (width over height).
  double rowsFor(double aspectRatio) => columns / aspectRatio;

  /// The nearest intersection to [position], both as fractions of a stage with
  /// [aspectRatio]. The stage edges count as intersections. Without a usable
  /// aspect (not laid out yet) the position is returned unchanged, not NaN.
  Offset snap(Offset position, double aspectRatio) {
    if (!aspectRatio.isFinite || aspectRatio <= 0) {
      return Offset(position.dx.clamp(0.0, 1.0), position.dy.clamp(0.0, 1.0));
    }
    final rows = rowsFor(aspectRatio);
    final x = ((position.dx * columns).round() / columns).clamp(0.0, 1.0);
    final y = ((position.dy * rows).round() / rows).clamp(0.0, 1.0);
    return Offset(x, y);
  }
}

/// Draws [grid] over its box.
class LayoutGridPainter extends CustomPainter {
  const LayoutGridPainter({required this.grid, required this.color});

  final LayoutGrid grid;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / grid.columns;
    if (cell <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i <= grid.columns; i++) {
      final x = i * cell;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += cell) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(LayoutGridPainter old) =>
      old.grid.columns != grid.columns || old.color != color;
}
