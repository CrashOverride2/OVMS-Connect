/// A one-off hint over a screen: a spotlight on a control, an arrow and a
/// sentence. Shown once per install.
///
/// A screen names its hint in [FeatureHint] (`core/utils/feature_hints.dart`),
/// gives the targets [GlobalKey]s and stacks a [FeatureHintOverlay] over its
/// scaffold while [FeatureHintStore.wasSeen] is false. Keep the `Stack` when the
/// overlay goes, or the scaffold is rebuilt from scratch.
///
/// The screen decides when to show it and records it as seen: after its own
/// load, and not while the keyboard is up, which the overlay cannot cover.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';

/// One step of a hint: the widget to point at and what to say about it.
/// [target] must share the overlay's render tree but need not be under its
/// `Stack`. A target not in the tree gets its text centred, without spotlight.
class FeatureHintStep {
  const FeatureHintStep({required this.target, required this.text, this.title});

  final GlobalKey target;
  final String text;
  final String? title;
}

/// The hint itself: a scrim with a hole around the current step's target, an
/// arrow from the text bubble, and a button to the next step or out. A tap
/// anywhere does the same as the button.
///
/// Laid out from the target's position relative to this widget, measured after
/// each frame, so it survives route transitions, tablet panes and rotation.
/// Nothing is drawn before the first measurement. A target below the fold is
/// scrolled into view first; one still outside the box gets no spotlight.
class FeatureHintOverlay extends StatefulWidget {
  const FeatureHintOverlay({
    super.key,
    required this.steps,
    required this.onDismissed,
    this.lastStepLabel,
    this.onSkip,
  }) : assert(steps.length > 0);

  final List<FeatureHintStep> steps;

  /// Called once, when the last step is dismissed; the screen then removes the
  /// overlay.
  final VoidCallback onDismissed;

  /// The last step's button label when more follows: "Next" inside the tour.
  final String? lastStepLabel;

  /// Set inside the tour: a second button that ends it on any step. The screen
  /// removes the overlay, as for [onDismissed].
  final VoidCallback? onSkip;

  @override
  State<FeatureHintOverlay> createState() => _FeatureHintOverlayState();
}

class _FeatureHintOverlayState extends State<FeatureHintOverlay> {
  int _index = 0;

  /// The target's bounds in this widget's coordinates; null while unmeasured or
  /// when the target is not in the tree.
  Rect? _targetRect;
  bool _measured = false;

  /// Set while the target is being scrolled into view; measurements wait, since
  /// one taken mid-scroll would misplace the hole. Starts true: the first
  /// reveal is pending from [initState].
  bool _revealing = true;

  /// Which reveal is current. *Next* during a scroll starts another one; only
  /// the latest may clear [_revealing] and measure.
  int _revealGeneration = 0;

  static const Duration _revealDuration = Duration(milliseconds: 300);

  FeatureHintStep get _step => widget.steps[_index];

  @override
  void initState() {
    super.initState();
    // The target may be mounted in the same frame as this overlay.
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealTarget());
  }

  @override
  void didUpdateWidget(FeatureHintOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.steps.length) _index = widget.steps.length - 1;
  }

  /// Scrolls the current step's target into view, then measures it.
  ///
  /// Every scrollable between target and overlay is asked with both "keep
  /// visible" policies: they leave a visible target alone and together move a
  /// list past either edge by the least amount.
  Future<void> _revealTarget() async {
    if (!mounted) return;
    final generation = ++_revealGeneration;
    final targetContext = _step.target.currentContext;
    if (targetContext != null && targetContext.mounted) {
      setState(() => _revealing = true);
      for (final policy in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        await Scrollable.ensureVisible(
          targetContext,
          alignmentPolicy: policy,
          duration: _revealDuration,
        );
        if (!mounted || generation != _revealGeneration) return;
        // A target replaced mid-scroll ends the scrolling, not the reveal:
        // returning would leave `_revealing` set and the overlay invisible and
        // undismissable. A target that is gone gets no spotlight.
        if (!targetContext.mounted) break;
      }
    }
    if (!mounted || generation != _revealGeneration) return;
    // Measured by the post-frame callback of the build this triggers: a
    // scroll's last tick lands before the frame that lays it out.
    setState(() => _revealing = false);
  }

  /// Measures the target after this frame. Scheduled from every build, because
  /// a late layout or a rotation moves the target without notice.
  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _revealing) return;
      final rect = _measureTarget();
      if (_measured && rect == _targetRect) return;
      // Content arriving above the target pushed it out of the box while the
      // hint was up. Nobody can scroll under the scrim, so reveal it again.
      final pushedOut = _measured && rect != null && !_withinBox(rect);
      setState(() {
        _targetRect = rect;
        _measured = true;
      });
      if (pushedOut) _revealTarget();
    });
  }

  /// Whether [rect], in this widget's coordinates, lies wholly inside it.
  /// Inclusive, since a reveal puts the target's edge on the box's, with some
  /// slack for scroll-offset rounding.
  bool _withinBox(Rect rect) {
    final own = context.findRenderObject();
    if (own is! RenderBox || !own.hasSize) return true;
    const slack = 0.5;
    return rect.left >= -slack &&
        rect.top >= -slack &&
        rect.right <= own.size.width + slack &&
        rect.bottom <= own.size.height + slack;
  }

  Rect? _measureTarget() {
    final own = context.findRenderObject();
    final target = _step.target.currentContext?.findRenderObject();
    if (own is! RenderBox || target is! RenderBox) return null;
    if (!own.attached || !target.attached || !own.hasSize || !target.hasSize) return null;
    return MatrixUtils.transformRect(target.getTransformTo(own), Offset.zero & target.size);
  }

  void _advance() {
    if (_index + 1 >= widget.steps.length) {
      widget.onDismissed();
      return;
    }
    setState(() {
      _index++;
      // Measured now, not a frame later, or the old hole would be drawn once
      // under the new text. Below the fold there is no spotlight until the
      // reveal has scrolled the target in.
      _targetRect = _measureTarget();
    });
    _revealTarget();
  }

  @override
  Widget build(BuildContext context) {
    _scheduleMeasure();
    // Subscribes to the keyboard, which moves the target; the rebuild
    // re-measures.
    MediaQuery.viewInsetsOf(context);

    final l10n = AppLocalizations.of(context)!;
    final palette = AppColors.of(context);
    final theme = Theme.of(context);
    final isLast = _index + 1 >= widget.steps.length;

    final hint = Semantics(
      container: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _advance,
        child: AnimatedOpacity(
          opacity: _measured ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              // The bubble is kept out of the system bars.
              final insets = MediaQuery.paddingOf(context);
              return Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: FeatureHintSpotlightPainter(
                      scrim: palette.scrim,
                      hole: FeatureHintGeometry.holeFor(size, _targetRect),
                      outlineColor: palette.accentHighlight,
                    ),
                  ),
                  // The bubble's place depends on its laid-out height, so a
                  // layout delegate places it and the arrow is painted on the
                  // bubble from the same geometry; neither waits a frame.
                  CustomSingleChildLayout(
                    delegate: _BubbleLayoutDelegate(
                      target: _targetRect,
                      insets: insets,
                    ),
                    child: CustomPaint(
                      foregroundPainter: FeatureHintArrowPainter(
                        box: size,
                        target: _targetRect,
                        insets: insets,
                        color: palette.accentHighlight,
                      ),
                      child: _HintBubble(
                        key: ValueKey(_index),
                        title: _step.title,
                        text: _step.text,
                        counter: widget.steps.length > 1
                            ? '${_index + 1}/${widget.steps.length}'
                            : null,
                        buttonLabel: isLast
                            ? (widget.lastStepLabel ?? l10n.featureHint_done)
                            : l10n.featureHint_next,
                        onPressed: _advance,
                        skipLabel:
                            widget.onSkip != null ? l10n.featureTour_end : null,
                        onSkip: widget.onSkip,
                        theme: theme,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    // Until the first measurement (the reveal may scroll for half a second) the
    // overlay is invisible and must ignore input, or a tap would dismiss the
    // hint unseen.
    return ExcludeSemantics(
      excluding: !_measured,
      child: IgnorePointer(ignoring: !_measured, child: hint),
    );
  }
}

/// Places the bubble from its laid-out height, which [FeatureHintGeometry]
/// needs and only a layout delegate has before painting.
class _BubbleLayoutDelegate extends SingleChildLayoutDelegate {
  const _BubbleLayoutDelegate({required this.target, required this.insets});

  final Rect? target;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tightFor(
        width: FeatureHintGeometry.bubbleWidthFor(constraints.biggest, insets),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => FeatureHintGeometry.compute(
        size,
        target,
        bubbleHeight: childSize.height,
        insets: insets,
      ).bubbleOffset;

  @override
  bool shouldRelayout(_BubbleLayoutDelegate oldDelegate) =>
      oldDelegate.target != target || oldDelegate.insets != insets;
}

/// Where the hole, the bubble and the arrow go for one target in one box; pure
/// geometry, testable without a widget tree.
///
/// The bubble stays inside the box less the system bars' [insets]. When the
/// target leaves little room the gap shrinks first; under [minArrowGap] the
/// bubble covers the target's edge and the arrow is dropped.
class FeatureHintGeometry {
  const FeatureHintGeometry({
    required this.hole,
    required this.bubbleLeft,
    required this.bubbleTop,
    required this.bubbleWidth,
    required this.arrow,
  });

  /// Padding around the target inside the hole.
  static const double holePadding = 6;

  /// Distance between the hole and the bubble when there is room; holds the
  /// arrow.
  static const double arrowGap = 56;

  /// The shortest gap the arrow is still drawn across.
  static const double minArrowGap = 24;

  /// The bubble's margin from the box's sides.
  static const double margin = 20;
  static const double maxBubbleWidth = 360;

  /// The cut-out; null when the target is not in the tree or outside the box.
  final RRect? hole;

  final double bubbleLeft;
  final double bubbleTop;
  final double bubbleWidth;

  Offset get bubbleOffset => Offset(bubbleLeft, bubbleTop);

  /// From the bubble's edge to the hole's; null without a hole or room.
  final ({Offset from, Offset to})? arrow;

  /// The cut-out around [target] in a box of [size]. Null for a target wholly
  /// outside the box: hole and bubble would both land off screen, leaving only
  /// the scrim.
  static RRect? holeFor(Size size, Rect? target) {
    if (target == null || !target.overlaps(Offset.zero & size)) return null;
    return RRect.fromRectAndRadius(target.inflate(holePadding), const Radius.circular(10));
  }

  /// The part of the box the bubble may occupy.
  static Rect _usable(Size size, EdgeInsets insets) =>
      insets.deflateRect(Offset.zero & size).deflate(margin);

  static double bubbleWidthFor(Size size, EdgeInsets insets) =>
      math.max(0, math.min(maxBubbleWidth, _usable(size, insets).width));

  static FeatureHintGeometry compute(
    Size size,
    Rect? target, {
    required double bubbleHeight,
    EdgeInsets insets = EdgeInsets.zero,
  }) {
    final usable = _usable(size, insets);
    final bubbleWidth = bubbleWidthFor(size, insets);
    final hole = holeFor(size, target);
    if (hole == null) {
      return FeatureHintGeometry(
        hole: null,
        bubbleLeft: usable.left + (usable.width - bubbleWidth) / 2,
        bubbleTop: math.max(usable.top, usable.center.dy - bubbleHeight / 2),
        bubbleWidth: bubbleWidth,
        arrow: null,
      );
    }
    // The bubble goes on the roomier side.
    final below = usable.bottom - hole.bottom > hole.top - usable.top;
    // The far edge stops at the margin; the gap shrinks before the bubble
    // moves over the target.
    final double top;
    final double gap;
    if (below) {
      top = math.max(usable.top, math.min(hole.bottom + arrowGap, usable.bottom - bubbleHeight));
      gap = top - hole.bottom;
    } else {
      top = math.max(usable.top, hole.top - arrowGap - bubbleHeight);
      gap = hole.top - (top + bubbleHeight);
    }
    // Centred under the target, kept inside the margins.
    final left = (hole.center.dx - bubbleWidth / 2)
        .clamp(usable.left, math.max(usable.left, usable.right - bubbleWidth))
        .toDouble();
    // Leaves the bubble near the target's column to stay nearly vertical, and
    // ends a little short of the hole.
    final fromX = hole.center.dx.clamp(left + 24, left + bubbleWidth - 24).toDouble();
    final arrow = gap < minArrowGap
        ? null
        : (
            from: Offset(fromX, below ? top : top + bubbleHeight),
            to: Offset(hole.center.dx, below ? hole.bottom + 6 : hole.top - 6),
          );
    return FeatureHintGeometry(
      hole: hole,
      bubbleLeft: left,
      bubbleTop: top,
      bubbleWidth: bubbleWidth,
      arrow: arrow,
    );
  }
}

/// The scrim with the hole. Public so a test can read the hole off the
/// [CustomPaint].
class FeatureHintSpotlightPainter extends CustomPainter {
  const FeatureHintSpotlightPainter({
    required this.scrim,
    required this.hole,
    required this.outlineColor,
  });

  final Color scrim;
  final RRect? hole;
  final Color outlineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final everything = Path()..addRect(Offset.zero & size);
    final hole = this.hole;
    final scrimPath = hole == null
        ? everything
        : Path.combine(PathOperation.difference, everything, Path()..addRRect(hole));
    canvas.drawPath(scrimPath, Paint()..color = scrim);

    if (hole != null) {
      canvas.drawRRect(
        hole,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = outlineColor,
      );
    }
  }

  @override
  bool shouldRepaint(FeatureHintSpotlightPainter old) =>
      old.scrim != scrim || old.hole != hole || old.outlineColor != outlineColor;
}

/// The arrow from the bubble to the hole. Painted on the bubble because the
/// geometry needs the bubble's size; draws in its coordinates, partly outside
/// its bounds.
class FeatureHintArrowPainter extends CustomPainter {
  const FeatureHintArrowPainter({
    required this.box,
    required this.target,
    required this.insets,
    required this.color,
  });

  final Size box;
  final Rect? target;
  final EdgeInsets insets;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final geometry = FeatureHintGeometry.compute(
      box,
      target,
      bubbleHeight: size.height,
      insets: insets,
    );
    final arrow = geometry.arrow;
    if (arrow == null) return;
    final from = arrow.from - geometry.bubbleOffset;
    final to = arrow.to - geometry.bubbleOffset;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(from, to, paint);
    // The head: two strokes back from the tip at 30°.
    final direction = (to - from).direction;
    const headLength = 11.0;
    const headAngle = math.pi / 6;
    for (final sign in [-1, 1]) {
      final angle = direction + math.pi + sign * headAngle;
      canvas.drawLine(
        to,
        to + Offset(math.cos(angle), math.sin(angle)) * headLength,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(FeatureHintArrowPainter old) =>
      old.box != box || old.target != target || old.insets != insets || old.color != color;
}

class _HintBubble extends StatelessWidget {
  const _HintBubble({
    super.key,
    required this.title,
    required this.text,
    required this.counter,
    required this.buttonLabel,
    required this.onPressed,
    required this.theme,
    this.skipLabel,
    this.onSkip,
  });

  final String? title;
  final String text;
  final String? counter;
  final String buttonLabel;
  final VoidCallback onPressed;
  final ThemeData theme;
  final String? skipLabel;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Material(
      color: palette.surfaceElevated,
      elevation: 6,
      shadowColor: palette.shadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: palette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null) ...[
              Text(
                title!,
                style: theme.textTheme.titleMedium?.copyWith(color: palette.accentPrimary),
              ),
              const SizedBox(height: 6),
            ],
            Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: palette.textPrimary)),
            const SizedBox(height: 4),
            Row(
              children: [
                if (counter != null)
                  Text(
                    counter!,
                    style: theme.textTheme.labelMedium?.copyWith(color: palette.textTertiary),
                  ),
                const Spacer(),
                if (onSkip != null)
                  TextButton(
                    onPressed: onSkip,
                    style: TextButton.styleFrom(
                        foregroundColor: palette.textSecondary),
                    child: Text(skipLabel!),
                  ),
                TextButton(onPressed: onPressed, child: Text(buttonLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
