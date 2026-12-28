import 'package:material_ui/material_ui.dart';

import '../../core/models/vehicle.dart';
import '../../core/theme/app_colors.dart';

/// The app bar's vehicle name, swiped left or right to the next or previous
/// saved vehicle (list order, wrapping).
///
/// Only as wide as the name (at least [minWidth]): the app bar centres a title
/// on the screen only when it is narrower than the gap between leading and
/// actions, or the name would shift from tab to tab.
///
/// A swipe during a pending switch counts from the vehicle asked for
/// ([_pendingId]); the provider queues switches, and two quick swipes would
/// otherwise compute the same neighbour.
class VehicleSwipeTitle extends StatefulWidget {
  const VehicleSwipeTitle({
    super.key,
    required this.vehicles,
    required this.activeVehicle,
    required this.title,
    required this.onSwitch,
    this.style,
  });

  final List<Vehicle> vehicles;
  final Vehicle? activeVehicle;
  final String title;
  final TextStyle? style;
  final Future<void> Function(Vehicle vehicle) onSwitch;

  /// The narrowest the swipe area gets, for a short name.
  static const double minWidth = 160;

  /// Distance or fling speed a horizontal drag needs to count as a swipe.
  static const double minDistance = 40;
  static const double minVelocity = 300;

  @override
  State<VehicleSwipeTitle> createState() => _VehicleSwipeTitleState();
}

class _VehicleSwipeTitleState extends State<VehicleSwipeTitle> {
  double _dragDx = 0;

  /// +1 when the last swipe went to the next vehicle (new name enters from the
  /// right), -1 for the previous, 0 for a switch made elsewhere.
  int _direction = 0;
  String? _pendingId;

  @override
  void didUpdateWidget(VehicleSwipeTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    final activeId = widget.activeVehicle?.id;
    if (oldWidget.activeVehicle?.id != activeId) {
      // A switch made elsewhere has no direction; a swiped one keeps the
      // swipe's.
      if (_pendingId == null) _direction = 0;
      if (activeId == _pendingId) _pendingId = null;
    }
    if (_pendingId != null && !widget.vehicles.any((v) => v.id == _pendingId)) {
      _pendingId = null;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final dx = _dragDx;
    _dragDx = 0;
    final int step;
    if (velocity <= -VehicleSwipeTitle.minVelocity ||
        (velocity.abs() < VehicleSwipeTitle.minVelocity &&
            dx <= -VehicleSwipeTitle.minDistance)) {
      step = 1;
    } else if (velocity >= VehicleSwipeTitle.minVelocity ||
        (velocity.abs() < VehicleSwipeTitle.minVelocity &&
            dx >= VehicleSwipeTitle.minDistance)) {
      step = -1;
    } else {
      return;
    }
    final vehicles = widget.vehicles;
    if (vehicles.length < 2) return;
    final fromId = _pendingId ?? widget.activeVehicle?.id;
    final from = vehicles.indexWhere((v) => v.id == fromId);
    final target = vehicles[
        ((from < 0 ? 0 : from) + step + vehicles.length) % vehicles.length];
    setState(() {
      _direction = step;
      _pendingId = target.id;
    });
    // An overtaken or refused switch never becomes active; the next swipe then
    // counts from the vehicle that is.
    widget.onSwitch(target).whenComplete(() {
      if (mounted && _pendingId == target.id) _pendingId = null;
    }).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final vehicles = widget.vehicles;
    final activeIndex =
        vehicles.indexWhere((v) => v.id == widget.activeVehicle?.id);
    final direction = _direction;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _dragDx = 0,
      onHorizontalDragUpdate: (d) => _dragDx += d.primaryDelta ?? 0,
      onHorizontalDragEnd: _onDragEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: VehicleSwipeTitle.minWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) {
                  final incoming =
                      child.key == ValueKey(widget.activeVehicle?.id);
                  final dx = direction == 0
                      ? 0.0
                      : (incoming ? direction : -direction).toDouble();
                  return FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: Offset(dx * 0.6, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: Text(
                  widget.title,
                  key: ValueKey(widget.activeVehicle?.id),
                  style: widget.style,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            // Position dots; past eight they would be noise.
            if (vehicles.length > 1 && vehicles.length <= 8)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < vehicles.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        width: i == activeIndex ? 10 : 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: i == activeIndex
                              ? AppColors.accentPrimary
                              : AppColors.textTertiary,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
