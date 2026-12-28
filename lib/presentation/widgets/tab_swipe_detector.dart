import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A horizontal swipe over [child] that asks for the next or previous tab, and
/// loses to every gesture under it: it accepts at the device's touch slop but
/// sees each move after the widgets below. A second finger rejects it.
///
/// An `InteractiveViewer` takes a pan only at twice the slop. One with nothing
/// to pan must stay out via [UnclaimedPan], or it wins brisk swipes; a zoomed
/// one goes first with [yieldToPan], which raises this slop past the pan's
/// ([_yieldingSlopFactor]).
///
/// Set [enabled] to false over the map: a platform view only gets pointers
/// nobody claimed, so this recognizer would steal its pan.
class TabSwipeDetector extends StatefulWidget {
  const TabSwipeDetector({
    super.key,
    required this.onSwipe,
    required this.child,
    this.onDragStart,
    this.onDragUpdate,
    this.onDragSettle,
    this.enabled = true,
    this.yieldToPan = false,
  });

  /// Called with +1 for a swipe to the left (the next tab) and -1 for one to
  /// the right (the previous tab).
  final ValueChanged<int> onSwipe;

  /// The drag itself, for content that moves with the finger: [onDragStart] when
  /// the recognizer has won, [onDragUpdate] per horizontal step in logical
  /// pixels (negative to the left). Each started drag ends in exactly one of
  /// [onSwipe] and [onDragSettle] (too short and slow, or cancelled).
  final VoidCallback? onDragStart;
  final ValueChanged<double>? onDragUpdate;
  final VoidCallback? onDragSettle;
  final bool enabled;

  /// Whether a one-finger pan under [child] (a zoomed `InteractiveViewer`) goes
  /// before the swipe.
  final bool yieldToPan;
  final Widget child;

  /// A swipe faster than this (logical px/s) counts whatever its length.
  static const double minFlingVelocity = 250.0;

  /// A slower drag counts from this share of the detector's width; letting go
  /// earlier takes it back.
  static const double minDragFraction = 0.35;

  static const double _yieldingSlopFactor = 2.5;

  @override
  State<TabSwipeDetector> createState() => _TabSwipeDetectorState();
}

class _TabSwipeDetectorState extends State<TabSwipeDetector> {
  double _dragDx = 0;

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final int step;
    if (velocity.abs() >= TabSwipeDetector.minFlingVelocity) {
      step = velocity < 0 ? 1 : -1;
    } else if (_dragDx.abs() >=
        (context.size?.width ?? double.infinity) *
            TabSwipeDetector.minDragFraction) {
      step = _dragDx < 0 ? 1 : -1;
    } else {
      widget.onDragSettle?.call();
      return;
    }
    widget.onSwipe(step);
  }

  @override
  Widget build(BuildContext context) {
    final double slop =
        (MediaQuery.maybeGestureSettingsOf(context)?.touchSlop ?? kTouchSlop) *
            (widget.yieldToPan ? TabSwipeDetector._yieldingSlopFactor : 1);
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        if (widget.enabled)
          _OneFingerHorizontalDrag:
              GestureRecognizerFactoryWithHandlers<_OneFingerHorizontalDrag>(
            () => _OneFingerHorizontalDrag(debugOwner: this),
            (instance) => instance
              ..gestureSettings = DeviceGestureSettings(touchSlop: slop)
              ..onStart = ((_) {
                _dragDx = 0;
                widget.onDragStart?.call();
              })
              ..onUpdate = ((d) {
                final delta = d.primaryDelta ?? 0;
                _dragDx += delta;
                widget.onDragUpdate?.call(delta);
              })
              ..onEnd = _onDragEnd
              ..onCancel = (() => widget.onDragSettle?.call()),
          ),
      },
      child: widget.child,
    );
  }
}

/// Keeps the `InteractiveViewer` that [builder] returns from claiming a
/// one-finger drag while [unclaimed] (nothing to pan), so the
/// [TabSwipeDetector] above gets it. Pinches are unaffected.
///
/// Works through the ambient gesture settings, the viewer's only source for its
/// pan slop (`panEnabled: false` still claims the drag). [builder] must wrap the
/// viewer's child in the `restore` it is handed, which gives the gestures in
/// there the device's settings back.
class UnclaimedPan extends StatelessWidget {
  const UnclaimedPan({
    super.key,
    required this.unclaimed,
    required this.builder,
  });

  final bool unclaimed;
  final Widget Function(
      BuildContext context, Widget Function(Widget child) restore) builder;

  /// Further than any finger travels.
  static const double _neverSlop = 1e6;

  @override
  Widget build(BuildContext context) {
    final data = MediaQuery.of(context);
    // Always present, so a change of [unclaimed] keeps the viewer's state.
    return MediaQuery(
      data: unclaimed
          ? data.copyWith(
              gestureSettings:
                  const DeviceGestureSettings(touchSlop: _neverSlop))
          : data,
      child: Builder(
        builder: (context) => builder(
            context, (child) => MediaQuery(data: data, child: child)),
      ),
    );
  }
}

/// A horizontal drag that gives up the moment a second finger comes down.
class _OneFingerHorizontalDrag extends HorizontalDragGestureRecognizer {
  _OneFingerHorizontalDrag({super.debugOwner});

  int _fingers = 0;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (++_fingers > 1) resolve(GestureDisposition.rejected);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _fingers = 0;
    super.didStopTrackingLastPointer(pointer);
  }
}
