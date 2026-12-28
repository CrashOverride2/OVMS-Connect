import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/material_symbols_data.dart';
import 'package:ovms_connect/core/utils/icon_utils.dart';

const String _iconFontFamily = 'MaterialSymbols';

/// Codepoints with names for searching; rendered via [DynamicIcon] in the UI.
final List<MapEntry<String, int>> selectableIcons = materialSymbolGlyphs
    .map((glyph) => MapEntry(glyph.name, glyph.codepoint))
    .toList();

/// Shows the searchable icon picker. Returns the hex codepoint (e.g. 0xEA01) of
/// the selected Material Symbols icon, or null if cancelled.
Future<String?> showIconPickerDialog(BuildContext context,
    {String? initialIconCodepoint}) async {
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) =>
        _IconPickerDialog(initialIconCodepoint: initialIconCodepoint),
  );
}

class _IconPickerDialog extends StatefulWidget {
  final String? initialIconCodepoint;

  const _IconPickerDialog({this.initialIconCodepoint});

  @override
  State<_IconPickerDialog> createState() => _IconPickerDialogState();
}

class _IconPickerDialogState extends State<_IconPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _selectedTileKey = GlobalKey();
  List<MapEntry<String, int>> _filteredIcons = [];
  bool _didAutoScrollToInitial = false;
  int? _initialCodepoint; // Scrolled to and marked

  @override
  void initState() {
    super.initState();
    _filteredIcons = selectableIcons;
    _initialCodepoint = _parseCodepoint(widget.initialIconCodepoint);
    _searchController.addListener(() {
      setState(() {}); // Shows/hides the clear button
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _filterIcons(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredIcons = selectableIcons;
      } else {
        _filteredIcons = selectableIcons
            .where((entry) =>
                entry.key.toLowerCase().contains(query.toLowerCase()))
            .toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount = (screenWidth / 70).floor().clamp(4, 8);

    _scrollToSelected(crossAxisCount);

    return AlertDialog(
      title: Text(l10n.iconPicker_title),
      contentPadding: const EdgeInsets.all(8),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: l10n.iconPicker_searchHint,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: l10n.a11y_clearSearch,
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            _filterIcons('');
                          },
                        )
                      : null,
                  border: const OutlineInputBorder(),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                onChanged: _filterIcons,
              ),
            ),
            Expanded(
              child: _filteredIcons.isEmpty
                  ? Center(
                      child: Text(
                        l10n.iconPicker_noResults,
                        style: TextStyle(color: AppColors.textTertiary),
                      ),
                    )
                  : GridView.builder(
                      controller: _scrollController,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 4,
                        mainAxisSpacing: 4,
                      ),
                      itemCount: _filteredIcons.length,
                      itemBuilder: (context, index) {
                        final entry = _filteredIcons[index];
                        final iconCodepointHex =
                            '0x${entry.value.toRadixString(16)}';
                        final isInitial =
                            _initialCodepoint == entry.value;
                        // Scroll target.
                        final tileKey = isInitial ? _selectedTileKey : null;

                        return Tooltip(
                          message: entry.key.replaceAll('_', ' '),
                          child: InkWell(
                            onTap: () {
                              Navigator.of(context).pop(iconCodepointHex);
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: isInitial
                                      ? AppColors.accentPrimary
                                      : AppColors.cardBorder,
                                  width: isInitial ? 3 : 1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                color: isInitial
                                    ? AppColors.accentPrimary.withValues(alpha: 0.1)
                                    : null,
                              ),
                              key: tileKey,
                              child: Stack(
                                children: [
                                  Center(
                                    child: DynamicIcon(
                                      codePoint: entry.value,
                                      fontFamily: _iconFontFamily,
                                      size: 32,
                                      color: isInitial ? AppColors.accentPrimary : null,
                                    ),
                                  ),
                                  if (isInitial)
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: Icon(
                                        Icons.history,
                                        size: 14,
                                        color: AppColors.accentPrimary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          child: Text(l10n.iconPicker_cancel),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }

  void _scrollToSelected(int crossAxisCount) {
    if (_didAutoScrollToInitial || _initialCodepoint == null) return;
    _didAutoScrollToInitial = true;

    final selectedIndex = _filteredIcons.indexWhere(
      (entry) => entry.value == _initialCodepoint,
    );

    if (selectedIndex == -1) return;

    final row = selectedIndex ~/ crossAxisCount;

    final totalRows = (_filteredIcons.length / crossAxisCount).ceil();

    void tryScrollToTarget([int attempts = 0]) {
      if (attempts > 5) return;

      // Works only once the target tile is built.
      final targetContext = _selectedTileKey.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.3,
          duration: const Duration(milliseconds: 300),
        );
        return;
      }

      // Not built yet: scroll closer first.
      if (!_scrollController.hasClients) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => tryScrollToTarget(attempts + 1));
        return;
      }

      final maxScroll = _scrollController.position.maxScrollExtent;
      if (maxScroll <= 0) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => tryScrollToTarget(attempts + 1));
        return;
      }

      final scrollFraction = (row - 1).clamp(0, totalRows - 1) /
          (totalRows - 1).clamp(1, totalRows);
      final targetOffset = (scrollFraction * maxScroll).clamp(0.0, maxScroll);

      _scrollController.jumpTo(targetOffset);

      // Then retry with ensureVisible next frame.
      WidgetsBinding.instance
          .addPostFrameCallback((_) => tryScrollToTarget(attempts + 1));
    }

    WidgetsBinding.instance.addPostFrameCallback((_) => tryScrollToTarget());
  }

  int? _parseCodepoint(String? hexString) {
    if (hexString == null || hexString.isEmpty) return null;
    final normalized = hexString.toLowerCase().replaceFirst('0x', '');
    return int.tryParse(normalized, radix: 16);
  }
}
