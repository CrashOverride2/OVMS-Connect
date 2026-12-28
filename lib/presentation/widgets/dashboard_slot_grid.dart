import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';

/// The dashboard's buttons as a fixed grid of [numDashboardSlots] cells,
/// [columns] across; shared by the dashboard's bar and its configuration.
///
/// An empty slot keeps its place. A long press picks a button up: dropped on
/// an empty cell it moves, on another button the two swap ([onMove]); let go
/// where it started it is [onPressInPlace].
class DashboardSlotGrid extends StatefulWidget {
  const DashboardSlotGrid({
    super.key,
    required this.occupied,
    required this.buildCell,
    required this.onMove,
    this.buildEmptyCell,
    this.onPressInPlace,
    this.hideEmptyRows = false,
    this.spreadOccupied = false,
    this.columns = 5,
    this.minCellHeight = 52,
    this.rowGap = 8,
  });

  /// The slots that hold a button.
  final Set<int> occupied;

  /// The button in an occupied slot.
  final Widget Function(BuildContext context, int slot) buildCell;

  /// What an empty slot shows; blank when null.
  final Widget Function(BuildContext context, int slot)? buildEmptyCell;

  final void Function(int from, int to) onMove;
  final void Function(int slot)? onPressInPlace;

  /// Leaves out rows without a button, except during a drag, when every cell is
  /// a drop target.
  final bool hideEmptyRows;

  /// Leaves out a row's empty cells so its buttons share the width evenly.
  /// Visual only: slots keep their indices, and the full grid is back during a
  /// drag.
  final bool spreadOccupied;

  final int columns;
  final double minCellHeight;
  final double rowGap;

  /// How far (logical pixels) a long press may wander and still be "in place".
  static const double inPlaceSlop = 18;

  @override
  State<DashboardSlotGrid> createState() => _DashboardSlotGridState();
}

class _DashboardSlotGridState extends State<DashboardSlotGrid> {
  int? _dragging;
  Offset _travel = Offset.zero;

  /// The farthest the finger got from the pick-up point: a button brought back
  /// is a cancelled move, not a press in place.
  double _maxTravel = 0;

  /// The height of the cell picked up, for its feedback.
  double? _feedbackHeight;

  bool get _inPlace => _maxTravel <= DashboardSlotGrid.inPlaceSlop;

  int get _rows => (numDashboardSlots / widget.columns).ceil();

  bool _rowHasButton(int row) {
    for (var c = 0; c < widget.columns; c++) {
      if (widget.occupied.contains(row * widget.columns + c)) return true;
    }
    return false;
  }

  void _endDrag() {
    if (mounted && _dragging != null) setState(() => _dragging = null);
  }

  Widget _cell(BuildContext context, int slot, double width) {
    final occupied = widget.occupied.contains(slot);
    final content = occupied
        ? widget.buildCell(context, slot)
        : (widget.buildEmptyCell?.call(context, slot) ??
            const SizedBox.shrink());

    Widget body = ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.minCellHeight),
      child: Center(child: content),
    );

    if (occupied) {
      // The feedback is built lazily, after [body] is replaced by the draggable
      // below; it must render the cell, not a second draggable.
      final cell = body;
      body = LongPressDraggable<int>(
        data: slot,
        // The grid tracks a single drag (`_dragging`, `_maxTravel`).
        maxSimultaneousDrags: 1,
        hapticFeedbackOnStart: true,
        // The cell can be wider (spread rows) and taller than the feedback,
        // with the button centred in both. The default anchor keeps the offset
        // from the cell's corner and would draw the button beside the finger.
        dragAnchorStrategy: (draggable, context, position) {
          final box = context.findRenderObject()! as RenderBox;
          final local = box.globalToLocal(position);
          _feedbackHeight = box.size.height;
          return Offset(
              (local.dx - (box.size.width - width) / 2).clamp(0.0, width),
              local.dy);
        },
        // Built after the anchor has measured the cell.
        feedback: Builder(
          builder: (context) => Material(
            color: Colors.transparent,
            child: SizedBox(
              width: width,
              height: _feedbackHeight,
              child: Opacity(opacity: 0.85, child: cell),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.3, child: cell),
        onDragStarted: () => setState(() {
          _dragging = slot;
          _travel = Offset.zero;
          _maxTravel = 0;
        }),
        onDragUpdate: (details) {
          _travel += details.delta;
          if (_travel.distance > _maxTravel) _maxTravel = _travel.distance;
        },
        // onDragEnd fires only while the draggable is mounted; the other two
        // always do, so a cell rebuilt mid-drag cannot leave the grid dragging.
        onDragEnd: (_) => _endDrag(),
        onDragCompleted: _endDrag,
        onDraggableCanceled: (velocity, offset) {
          _endDrag();
          // The grid may be gone after a vehicle switch.
          if (mounted && _inPlace) {
            widget.onPressInPlace?.call(slot);
          }
        },
        child: cell,
      );
    }

    return DragTarget<int>(
      onWillAcceptWithDetails: (details) => details.data != slot,
      onAcceptWithDetails: (details) {
        // A press that did not travel is in place whatever cell is under it
        // now: the pick-up reveals empty rows, which can shift the button away
        // from under the finger.
        if (!mounted) return;
        if (_inPlace) {
          widget.onPressInPlace?.call(details.data);
          return;
        }
        HapticFeedback.selectionClick();
        widget.onMove(details.data, slot);
      },
      builder: (context, candidates, _) {
        final hovered = candidates.isNotEmpty;
        final showOutline = _dragging != null && _dragging != slot;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: hovered
                ? AppColors.accentPrimary.withValues(alpha: 0.12)
                : Colors.transparent,
            border: Border.all(
              color: showOutline
                  ? AppColors.accentPrimary
                      .withValues(alpha: hovered ? 0.9 : 0.35)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: body,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final cellWidth = constraints.maxWidth.isFinite
          ? constraints.maxWidth / widget.columns
          : 64.0;
      final spread = widget.spreadOccupied && _dragging == null;
      final rows = <Widget>[];
      for (var row = 0; row < _rows; row++) {
        if (widget.hideEmptyRows && _dragging == null && !_rowHasButton(row)) {
          continue;
        }
        if (rows.isNotEmpty) rows.add(SizedBox(height: widget.rowGap));
        // Keyed: a row revealed for a drag must not take over another row's
        // elements, the dragged button among them.
        rows.add(IntrinsicHeight(
          key: ValueKey<int>(row),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            // Keyed for the same reason: a drag brings back the cells
            // [spreadOccupied] left out.
            children: [
              for (var c = 0; c < widget.columns; c++)
                if (row * widget.columns + c >= numDashboardSlots)
                  Spacer(key: ValueKey<String>('spacer-$row-$c'))
                else if (!spread ||
                    widget.occupied.contains(row * widget.columns + c))
                  Expanded(
                      key: ValueKey<int>(row * widget.columns + c),
                      child: _cell(
                          context, row * widget.columns + c, cellWidth)),
            ],
          ),
        ));
      }
      return Column(mainAxisSize: MainAxisSize.min, children: rows);
    });
  }
}
