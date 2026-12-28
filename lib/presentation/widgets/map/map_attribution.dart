import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:maplibre/maplibre.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';

/// The map's source attribution, as an (i) button that starts collapsed.
///
/// Replaces the plugin's `SourceAttribution`, which opens expanded until the
/// first camera change (never, on the trip preview) and by default sits under
/// the map screen's FABs.
///
/// Must be used inside [MapLibreMap.children]: it reads the style and the
/// camera off the map's inherited model.
class MapAttribution extends StatefulWidget {
  const MapAttribution({
    super.key,
    this.alignment = Alignment.bottomRight,
    this.padding = const EdgeInsets.all(10),
  });

  /// Corner the button is drawn in.
  final Alignment alignment;

  /// Gap kept to the edges of the map box.
  final EdgeInsets padding;

  @override
  State<MapAttribution> createState() => _MapAttributionState();
}

class _MapAttributionState extends State<MapAttribution> {
  bool _expanded = false;

  /// Camera the panel was opened on; moving the map folds it away.
  MapCamera? _expandedAt;

  @override
  Widget build(BuildContext context) {
    final style = MapController.maybeOf(context)?.style;
    final camera = MapCamera.maybeOf(context);
    if (style == null || camera == null) return const SizedBox.shrink();

    // Fold away on a camera move. No setState: this build already runs because
    // the camera changed.
    if (_expanded && _expandedAt != null && _expandedAt != camera) {
      _expanded = false;
      _expandedAt = null;
    }

    final palette = AppColors.of(context);
    final attributions = [
      '<a href="https://pub.dev/packages/maplibre">MapLibre</a>',
      ...style.getAttributionsSync(),
    ];

    // Clears rounded corners and the system insets.
    return SafeArea(
      child: Container(
        alignment: widget.alignment,
        padding: widget.padding,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.surfaceElevated.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_expanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 5, 0, 5),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width / 2,
                    ),
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 2,
                      children: [
                        for (final html in attributions) _AttributionText(html),
                      ],
                    ),
                  ),
                ),
              SizedBox.square(
                dimension: 30,
                child: IconButton(
                  onPressed: () => setState(() {
                    _expanded = !_expanded;
                    _expandedAt = _expanded ? camera : null;
                  }),
                  icon: const Icon(Icons.info_outline, size: 18),
                  color: palette.textSecondary,
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One attribution entry. The style spec delivers HTML, so the links are pulled
/// out of the markup to stay tappable.
class _AttributionText extends StatefulWidget {
  const _AttributionText(this.html);

  final String html;

  @override
  State<_AttributionText> createState() => _AttributionTextState();
}

class _AttributionTextState extends State<_AttributionText> {
  /// Tap recognizers hold resources and outlive the build that created them;
  /// disposed with the widget.
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final palette = AppColors.of(context);
    final baseStyle = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: palette.textSecondary);
    final spans = <TextSpan>[];

    for (final node in html_parser.parse(widget.html).body!.nodes) {
      if (node is dom.Text) {
        spans.add(TextSpan(text: node.text));
      } else if (node is dom.Element && node.localName == 'a') {
        final href = node.attributes['href'];
        final recognizer = TapGestureRecognizer()
          ..onTap = href == null
              ? null
              : () => launchUrl(Uri.parse(href),
                  mode: LaunchMode.externalApplication);
        _recognizers.add(recognizer);
        spans.add(TextSpan(
          text: node.text,
          style: TextStyle(
            color: palette.accentPrimary,
            decoration: TextDecoration.underline,
            decorationColor: palette.accentPrimary,
          ),
          recognizer: recognizer,
        ));
      }
    }

    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}
