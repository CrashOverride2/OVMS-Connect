import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/theme/app_colors.dart';

/// Renders the Markdown subset the bundled guides are written in: headings,
/// paragraphs, bullets, numbered steps, bold, inline code and callouts. Unknown
/// syntax is plain text. The guides' PDFs come from the same files, so
/// `tool/build_getting_started_pdf.py` must support the same subset.
///
/// Extension: a line holding only `[[name]]`, e.g. `[[action:setup]]`, renders
/// what the caller supplies through [directives].
class SimpleMarkdown extends StatelessWidget {
  const SimpleMarkdown({
    super.key,
    required this.source,
    this.directives = const {},
    this.anchors = const {},
  });

  final String source;

  /// Widgets to substitute for `[[name]]` lines, by name.
  final Map<String, WidgetBuilder> directives;

  /// Keys to attach at `[[anchor:name]]` lines, by name, so a caller can scroll
  /// to a section. An anchor renders nothing, and the PDF drops it.
  final Map<String, GlobalKey> anchors;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _blocks(context),
    );
  }

  /// Renders the guide subset. Text is accumulated per block and marked up once
  /// at its end, because emphasis can span source lines.
  List<Widget> _blocks(BuildContext context) {
    final theme = Theme.of(context);
    final widgets = <Widget>[];
    final paragraph = StringBuffer();
    final quote = StringBuffer();
    final item = StringBuffer();
    String? itemMarker;

    void append(StringBuffer buffer, String text) {
      if (buffer.isNotEmpty) buffer.write(' ');
      buffer.write(text);
    }

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text.rich(
            _inline(paragraph.toString(), theme.textTheme.bodyMedium)),
      ));
      paragraph.clear();
    }

    void flushQuote() {
      if (quote.isEmpty) return;
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
            border: Border(left: BorderSide(color: AppColors.info, width: 3)),
          ),
          child:
              Text.rich(_inline(quote.toString(), theme.textTheme.bodySmall)),
        ),
      ));
      quote.clear();
    }

    void flushItem() {
      if (item.isEmpty) return;
      widgets.add(Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              child: Text(
                itemMarker ?? '•',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.accentPrimary),
              ),
            ),
            Expanded(
              child: Text.rich(
                  _inline(item.toString(), theme.textTheme.bodyMedium)),
            ),
          ],
        ),
      ));
      item.clear();
      itemMarker = null;
    }

    for (final raw in source.split('\n')) {
      final trimmed = raw.trim();

      if (trimmed.startsWith('> ')) {
        flushParagraph();
        flushItem();
        append(quote, trimmed.substring(2).trim());
        continue;
      }
      flushQuote();

      if (trimmed.isEmpty) {
        flushParagraph();
        flushItem();
        continue;
      }

      final directive = RegExp(r'^\[\[(\w[\w:-]*)\]\]$').firstMatch(trimmed);
      if (directive != null) {
        flushParagraph();
        flushItem();
        final name = directive.group(1)!;
        if (name.startsWith('anchor:')) {
          final key = anchors[name.substring('anchor:'.length)];
          widgets.add(SizedBox.shrink(key: key));
          continue;
        }
        final builder = directives[name];
        if (builder != null) {
          widgets.add(Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: builder(context),
          ));
        }
        continue;
      }

      if (trimmed.startsWith('#')) {
        flushParagraph();
        flushItem();
        final level = trimmed.indexOf(' ');
        // Three tiers, so a sub-step does not look like the next step.
        final style = switch (level) {
          1 => theme.textTheme.headlineSmall,
          2 => theme.textTheme.titleMedium,
          _ => theme.textTheme.titleSmall,
        };
        widgets.add(Padding(
          padding: EdgeInsets.only(top: level == 1 ? 0 : 16, bottom: 8),
          child: Text(
            trimmed.substring(level + 1).trim(),
            style: style?.copyWith(fontWeight: FontWeight.bold),
          ),
        ));
        continue;
      }

      final bullet = RegExp(r'^[-*]\s+(.*)$').firstMatch(trimmed);
      final numbered = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(trimmed);
      if (bullet != null || numbered != null) {
        flushParagraph();
        flushItem();
        itemMarker = numbered != null ? '${numbered.group(1)}.' : '•';
        item.write(numbered != null ? numbered.group(2)! : bullet!.group(1)!);
        continue;
      }

      // An indented line under an open list item continues it.
      if (item.isNotEmpty && raw.startsWith(' ')) {
        append(item, trimmed);
        continue;
      }

      append(paragraph, trimmed);
    }

    flushParagraph();
    flushQuote();
    flushItem();
    return widgets;
  }

  /// Bold, italic and inline code, not nested. Bold comes first in the pattern
  /// so `**x**` is not read as an empty italic.
  static TextSpan _inline(String text, TextStyle? base) {
    final spans = <TextSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|\*(.+?)\*|`(.+?)`');
    var index = 0;
    for (final match in pattern.allMatches(text)) {
      if (match.start > index) {
        spans.add(TextSpan(text: text.substring(index, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(TextSpan(
            text: match.group(1),
            style: const TextStyle(fontWeight: FontWeight.bold)));
      } else if (match.group(2) != null) {
        spans.add(TextSpan(
            text: match.group(2),
            style: const TextStyle(fontStyle: FontStyle.italic)));
      } else {
        spans.add(TextSpan(
            text: match.group(3),
            style: const TextStyle(fontFamily: 'RobotoMono')));
      }
      index = match.end;
    }
    if (index < text.length) spans.add(TextSpan(text: text.substring(index)));
    return TextSpan(style: base, children: spans);
  }
}
