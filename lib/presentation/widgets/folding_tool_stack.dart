import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// A stack of floating tool buttons folded to one button until asked for, since
/// they cover the map or the vehicle stage.
///
/// Using a tool folds the stack after [foldDelay], restarted by every further
/// press; the toggle folds it at once. A [Listener] around [tools] detects the
/// presses, so the buttons need not know about the fold.
class FoldingToolStack extends StatefulWidget {
  const FoldingToolStack({
    super.key,
    required this.tools,
    required this.icon,
    required this.tooltip,
    required this.closeTooltip,
    this.foldDelay = defaultFoldDelay,
    this.spacing = 10,
    this.bottomSpacing = 0,
    this.toggleColor,
    this.toggleForegroundColor,
    this.heroTag = 'folding_tool_stack_toggle',
  });

  /// The unfolded tools, laid out by the caller. Must be sized to the buttons,
  /// not to the slot: a hint spotlights this widget's box.
  final Widget tools;

  /// The toggle's icon while folded; unfolded it is a close icon.
  final IconData icon;
  final String tooltip;
  final String closeTooltip;

  final Duration foldDelay;
  final double spacing;
  final double bottomSpacing;
  final Color? toggleColor;
  final Color? toggleForegroundColor;
  final Object heroTag;

  static const Duration defaultFoldDelay = Duration(milliseconds: 1500);
  static const Duration transitionDuration = Duration(milliseconds: 220);

  @override
  State<FoldingToolStack> createState() => _FoldingToolStackState();
}

class _FoldingToolStackState extends State<FoldingToolStack> {
  bool _expanded = false;
  Timer? _fold;

  @override
  void dispose() {
    _fold?.cancel();
    super.dispose();
  }

  void _toggle() {
    _fold?.cancel();
    _fold = null;
    setState(() => _expanded = !_expanded);
  }

  void _scheduleFold() {
    _fold?.cancel();
    _fold = Timer(widget.foldDelay, () {
      _fold = null;
      if (mounted && _expanded) setState(() => _expanded = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedSwitcher(
          duration: FoldingToolStack.transitionDuration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.85, end: 1).animate(animation),
              alignment: Alignment.bottomRight,
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.bottomRight,
            children: [...previous, if (current != null) current],
          ),
          child: _expanded
              ? Listener(
                  key: const ValueKey('tools'),
                  behavior: HitTestBehavior.translucent,
                  onPointerUp: (_) => _scheduleFold(),
                  child: Padding(
                    padding: EdgeInsets.only(bottom: widget.spacing),
                    child: widget.tools,
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('folded')),
        ),
        FloatingActionButton.small(
          heroTag: widget.heroTag,
          onPressed: _toggle,
          tooltip: _expanded ? widget.closeTooltip : widget.tooltip,
          backgroundColor: _expanded
              ? theme.colorScheme.surfaceContainerHighest
              : widget.toggleColor,
          foregroundColor: _expanded
              ? theme.colorScheme.onSurface
              : widget.toggleForegroundColor,
          child: AnimatedSwitcher(
            duration: FoldingToolStack.transitionDuration,
            transitionBuilder: (child, animation) => RotationTransition(
              turns: Tween<double>(begin: 0.75, end: 1).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Icon(
              _expanded ? Icons.close : widget.icon,
              key: ValueKey(_expanded),
            ),
          ),
        ),
        if (widget.bottomSpacing > 0) SizedBox(height: widget.bottomSpacing),
      ],
    );
  }
}
