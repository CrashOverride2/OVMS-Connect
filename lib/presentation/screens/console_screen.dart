import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/feature_hint_overlay.dart';

const String prefsKeyConsoleHistory = 'console_command_history';
const int maxHistoryLength = 20;

/// The favorites trimmed, non-empty and unique, in first-seen order.
///
/// Needed because a configuration restore checks a string list only for its
/// type, and a duplicate would crash the reorder sheet, which keys its rows on
/// the text.
List<String> normalizeConsoleFavorites(Iterable<String> raw) {
  final seen = <String>{};
  return [
    for (final command in raw)
      if (command.trim().isNotEmpty && seen.add(command.trim())) command.trim(),
  ];
}

/// The app's font at the console's size, shared by the log, the input, the
/// action sheet and the reorder sheet.
TextStyle _monospaceStyle(BuildContext context) => TextStyle(
      fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
      fontSize: 13.5,
      letterSpacing: 0.5,
    );

class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key});

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  final TextEditingController _commandController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _commandFocusNode = FocusNode();
  final List<Map<String, String>> _consoleLog = [];
  StreamSubscription? _consoleResponseSubscription;

  /// Whether a command is out and unanswered. A notifier, because the action
  /// sheet is a separate route that a `setState` here does not reach.
  final ValueNotifier<bool> _isLoading = ValueNotifier<bool>(false);

  List<String> _commandHistory = [];
  int _historyIndex = -1;

  /// The strip above the input, in user order. Plain console text, unlike the
  /// custom commands, and always in the [normalizeConsoleFavorites] form.
  List<String> _favorites = [];

  /// Whether the one-off favorites hint is up; decided in
  /// [_loadStoredCommands]. The keyboard is held back until it is gone, since
  /// the overlay cannot cover the keyboard.
  bool _showFavoritesHint = false;
  final GlobalKey _favoriteStarKey = GlobalKey();
  final GlobalKey _favoritesStripKey = GlobalKey();
  final GlobalKey _inputBarKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadStoredCommands();
    _commandController.addListener(_onCommandTextChanged);
    final ovmsProvider = Provider.of<OvmsDataProvider>(context, listen: false);
    _consoleResponseSubscription = ovmsProvider.consoleResponses.listen((responseMap) {
      if (mounted) {
        setState(() {
          _consoleLog.add({
            'type': 'received',
            'text': responseMap['response']!,
            'original_command': responseMap['command']!,
            'requestId': responseMap['requestId']!,
          });
          _isLoading.value = false;
          _scrollToBottom();
        });
      }
    });
  }

  @override
  void dispose() {
    _commandController.removeListener(_onCommandTextChanged);
    _commandController.dispose();
    _scrollController.dispose();
    _commandFocusNode.dispose();
    _isLoading.dispose();
    _consoleResponseSubscription?.cancel();
    super.dispose();
  }

  void _onCommandTextChanged() {
    if (mounted) {
      setState(() {
      });
    }
  }

  Future<void> _loadStoredCommands() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final storedFavorites = prefs.getStringList(prefsKeyConsoleFavorites) ?? const [];
    final favorites = normalizeConsoleFavorites(storedFavorites);
    // Also shown when favorites already exist: "Show hints again" is used by
    // exactly those users.
    final showHint = !FeatureHintStore.wasSeen(prefs, FeatureHint.consoleFavorites);
    setState(() {
      _commandHistory = prefs.getStringList(prefsKeyConsoleHistory) ?? [];
      _favorites = favorites;
      _showFavoritesHint = showHint;
    });
    // Marked as seen when shown, not when dismissed, so a killed app does not
    // show it again.
    if (showHint) {
      await FeatureHintStore.markSeen(prefs, FeatureHint.consoleFavorites);
    } else {
      _focusInput();
    }
    // Write the tidied list back, so the next backup carries it.
    if (!listEquals(favorites, storedFavorites)) {
      await prefs.setStringList(prefsKeyConsoleFavorites, favorites);
    }
  }

  /// Focuses the command field, deferred by a frame so it also works from a
  /// `setState` that has not been laid out yet.
  void _focusInput() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) FocusScope.of(context).requestFocus(_commandFocusNode);
    });
  }

  void _dismissFavoritesHint() {
    setState(() => _showFavoritesHint = false);
    _focusInput();
  }

  /// Points at the star and at the strip, or at the input bar while there is no
  /// strip.
  List<FeatureHintStep> _favoritesHintSteps(AppLocalizations l10n) => [
        FeatureHintStep(
          target: _favoriteStarKey,
          title: l10n.console_favorites,
          text: l10n.consoleHint_favoritesStar,
        ),
        FeatureHintStep(
          target: _favorites.isEmpty ? _inputBarKey : _favoritesStripKey,
          title: l10n.console_favorites,
          text: l10n.consoleHint_favoritesStrip,
        ),
      ];

  Future<void> _saveCommandToHistory(String command) async {
    if (command.isEmpty) return;
    setState(() {
      _commandHistory.remove(command);
      _commandHistory.insert(0, command);
      if (_commandHistory.length > maxHistoryLength) {
        _commandHistory = _commandHistory.sublist(0, maxHistoryLength);
      }
      _historyIndex = -1;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefsKeyConsoleHistory, _commandHistory);
  }

  bool _isFavorite(String command) => _favorites.contains(command.trim());

  /// The only writer of the list: strip and preference change together.
  Future<void> _setFavorites(List<String> next) async {
    setState(() => _favorites = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(prefsKeyConsoleFavorites, List.of(next));
  }

  /// Adds or removes [command], matched on the trimmed text.
  Future<void> _toggleFavorite(String command) async {
    final trimmed = command.trim();
    if (trimmed.isEmpty) return;
    final next = List.of(_favorites);
    if (!next.remove(trimmed)) next.add(trimmed);
    await _setFavorites(next);
  }

  /// Opens the reorder sheet. Every change is written at once, so swiping the
  /// sheet away loses nothing.
  void _showReorderSheet() {
    showModalBottomSheet<void>(
      context: context,
      // Drag-to-dismiss would compete with the vertical row drag.
      enableDrag: false,
      builder: (_) => _FavoritesReorderSheet(
        favorites: _favorites,
        onChanged: _setFavorites,
      ),
    );
  }

  void _navigateHistory(bool goUp) {
    if (_commandHistory.isEmpty) return;

    setState(() {
      if (goUp) {
        if (_historyIndex < _commandHistory.length - 1) {
          _historyIndex++;
        }
      } else {
        if (_historyIndex > 0) {
          _historyIndex--;
        } else {
          _historyIndex = -1; 
        }
      }

      if (_historyIndex != -1) {
        _commandController.text = _commandHistory[_historyIndex];
      } else {
        _commandController.clear();
      }
      _commandController.selection = TextSelection.fromPosition(
        TextPosition(offset: _commandController.text.length),
      );
    });
  }

  /// Puts [command] into the input field for editing; the favorite itself is
  /// untouched.
  void _insertIntoInput(String command) {
    _historyIndex = -1;
    _commandController.text = command;
    _commandController.selection = TextSelection.collapsed(offset: command.length);
    FocusScope.of(context).requestFocus(_commandFocusNode);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Sends the input field and clears it; the keyboard stays up.
  Future<void> _sendCommand() async {
    final command = _commandController.text.trim();
    if (command.isEmpty || _isLoading.value) {
      FocusScope.of(context).requestFocus(_commandFocusNode);
      return;
    }
    _commandController.clear();
    FocusScope.of(context).requestFocus(_commandFocusNode);
    await _send(command);
  }

  /// Sends [command] as if typed, with history and log entry, but leaves the
  /// input field and the keyboard alone.
  ///
  /// The busy flag is raised before the first `await`; otherwise a double tap
  /// passes the guard while the history is still being written.
  Future<void> _send(String command) async {
    if (command.isEmpty || _isLoading.value) return;

    setState(() {
      _isLoading.value = true;
      _consoleLog.add({'type': 'sent', 'text': command});
      _scrollToBottom();
    });

    await _saveCommandToHistory(command);

    if (!mounted) return;

    final ovmsProvider = context.read<OvmsDataProvider>();
    await ovmsProvider.sendCommand(command);
  }

  /// The actions for one command, opened by a long press on a favorite chip or
  /// on a sent line in the log.
  void _showCommandSheet(String command) {
    final l10n = AppLocalizations.of(context)!;
    final isFavorite = _isFavorite(command);
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(
                  command,
                  style: _monospaceStyle(ctx).copyWith(color: AppColors.of(ctx).consoleTextSent),
                ),
              ),
              const Divider(height: 1),
              // Live: an answer can land while the sheet is open.
              ValueListenableBuilder<bool>(
                valueListenable: _isLoading,
                builder: (_, busy, __) => ListTile(
                  leading: const Icon(Icons.send_outlined),
                  title: Text(l10n.console_sendCommand),
                  enabled: !busy,
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _send(command);
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.keyboard_outlined),
                title: Text(l10n.console_insertCommand),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _insertIntoInput(command);
                },
              ),
              ListTile(
                leading: Icon(isFavorite ? Icons.star : Icons.star_border),
                title: Text(isFavorite ? l10n.console_removeFavorite : l10n.console_addFavorite),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _toggleFavorite(command);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ovmsProvider = context.watchVehicleChrome();
    final String draft = _commandController.text.trim();
    final bool busy = _isLoading.value;
    final bool canSend = draft.isNotEmpty && !busy;
    final bool draftIsFavorite = draft.isNotEmpty && _isFavorite(draft);
    final String promptText = "${ovmsProvider.activeVehicle?.id.toUpperCase() ?? 'OVMS'}\$ ";

    final TextStyle baseMonospaceStyle = _monospaceStyle(context);
    final TextStyle promptStyle = baseMonospaceStyle.copyWith(color: AppColors.consolePrompt, fontWeight: FontWeight.w600);
    final TextStyle sentCommandStyle = baseMonospaceStyle.copyWith(color: AppColors.consoleTextSent);
    final TextStyle receivedTextStyle = baseMonospaceStyle.copyWith(color: AppColors.consoleTextReceived);
    final TextStyle errorTextStyleForLog = baseMonospaceStyle.copyWith(color: AppColors.consoleTextError);

    String getTranslatedResponse(String responseKey) {
      switch(responseKey) {
        case 'error_notConnected': return l10n.error_notConnected;
        case 'error_ovmsIdsMissing': return l10n.error_ovmsIdsMissing;
        case 'error_commandTimedOut': return l10n.error_commandTimedOut;
        default: return responseKey;
      }
    }


    final scaffold = Scaffold(
      backgroundColor: AppColors.surfaceBase, 
      appBar: AppBar( 
        title: Text(l10n.console_title, style: theme.appBarTheme.titleTextStyle),
        actions: [
          // Bookmarks the input field's text; disabled while it is empty.
          IconButton(
            key: _favoriteStarKey,
            icon: Icon(draftIsFavorite ? Icons.star : Icons.star_border),
            tooltip: draftIsFavorite ? l10n.console_removeFavorite : l10n.console_addFavorite,
            onPressed: draft.isEmpty ? null : () => _toggleFavorite(draft),
          ),
          IconButton(
            icon: const Icon(Icons.swap_vert),
            tooltip: l10n.console_reorderFavorites,
            onPressed: _favorites.isEmpty ? null : _showReorderSheet,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Container( 
                color: AppColors.surfaceBase,
                child: Scrollbar(
                  thumbVisibility: true,
                  controller: _scrollController,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
                    itemCount: _consoleLog.length,
                    itemBuilder: (context, index) {
                      final logEntry = _consoleLog[index];
                      final isSent = logEntry['type'] == 'sent';

                      if (isSent) {
                        final sentText = logEntry['text']!;
                        return InkWell(
                          onLongPress: () => _showCommandSheet(sentText),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.5),
                            child: RichText(
                              text: TextSpan(
                                style: baseMonospaceStyle,
                                children: <TextSpan>[
                                  TextSpan(text: promptText, style: promptStyle),
                                  TextSpan(text: sentText, style: sentCommandStyle),
                                ],
                              ),
                            ),
                          ),
                        );
                      } else {
                        final responseText = getTranslatedResponse(logEntry['text']!);
                        bool isError = responseText.startsWith('Error:') || responseText.startsWith('Fehler:') || responseText == l10n.error_commandTimedOut;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.5),
                          child: SelectableText(
                            responseText,
                            style: isError ? errorTextStyleForLog : receivedTextStyle,
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ),
            if (busy) Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.0),
              child: LinearProgressIndicator(
                  minHeight: 2, 
                  backgroundColor: AppColors.surfaceInput, 
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.consolePrompt) 
              ),
            ),
            if (_favorites.isNotEmpty)
              Container(
                key: _favoritesStripKey,
                color: AppColors.surfaceInput,
                height: 44,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 10.0, right: 4.0),
                      child: Icon(
                        Icons.star,
                        size: 16,
                        color: AppColors.consolePrompt.withValues(alpha: 0.6),
                        semanticLabel: l10n.console_favorites,
                      ),
                    ),
                    Expanded(
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 4.0),
                        itemCount: _favorites.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6.0),
                        itemBuilder: (context, index) {
                          final command = _favorites[index];
                          return Center(
                            child: _FavoriteChip(
                              command: command,
                              style: baseMonospaceStyle,
                              onTap: busy ? null : () => _send(command),
                              onLongPress: () => _showCommandSheet(command),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            Container( 
              key: _inputBarKey,
              color: AppColors.surfaceInput,
              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0), 
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commandController,
                      focusNode: _commandFocusNode,
                      style: sentCommandStyle, 
                      cursorColor: AppColors.consolePrompt,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        prefixText: promptText,
                        prefixStyle: promptStyle,
                        hintText: l10n.console_hint,
                        hintStyle: baseMonospaceStyle.copyWith(color: AppColors.consolePrompt.withValues(alpha:0.5)),
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        isDense: true,
                        fillColor: Colors.transparent, // Input field is transparent over bgInput
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6), 
                      ),
                      textInputAction: TextInputAction.send,
                      onSubmitted: canSend ? (_) => _sendCommand() : null,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_outlined),
                    tooltip: l10n.console_prevCommand,
                    iconSize: 20,
                    color: AppColors.consolePrompt,
                    disabledColor: AppColors.consolePrompt.withValues(alpha:0.4),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(), 
                    visualDensity: VisualDensity.compact,
                    onPressed: _commandHistory.isNotEmpty ? () => _navigateHistory(true) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward_outlined),
                    tooltip: l10n.console_nextCommand,
                    iconSize: 20, 
                    color: AppColors.consolePrompt,
                    disabledColor: AppColors.consolePrompt.withValues(alpha:0.4),
                    padding: EdgeInsets.zero, 
                    constraints: const BoxConstraints(), 
                    visualDensity: VisualDensity.compact,
                    onPressed: _commandHistory.isNotEmpty ? () => _navigateHistory(false) : null,
                  ),
                  const SizedBox(width: 4.0), 
                  IconButton(
                    icon: const Icon(Icons.send_outlined),
                    iconSize: 24,
                    tooltip: l10n.console_sendCommand,
                    color: canSend ? AppColors.consoleIcon : AppColors.consoleIconDisabled,
                    padding: const EdgeInsets.only(left: 4, right: 2), 
                    constraints: const BoxConstraints(),
                    visualDensity: VisualDensity.compact,
                    onPressed: canSend ? _sendCommand : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    // The scaffold is always a child of this stack, hint or no hint: moving it
    // would rebuild it and drop the field's focus.
    return Stack(
      fit: StackFit.expand,
      children: [
        scaffold,
        if (_showFavoritesHint)
          FeatureHintOverlay(
            steps: _favoritesHintSteps(l10n),
            onDismissed: _dismissFavoritesHint,
          ),
      ],
    );
  }
}

/// One favorite in the strip: tap sends it, long press opens its actions. Long
/// commands are ellipsized; the sheet shows them whole.
class _FavoriteChip extends StatelessWidget {
  final String command;
  final TextStyle style;
  final VoidCallback? onTap;
  final VoidCallback onLongPress;

  const _FavoriteChip({
    required this.command,
    required this.style,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppColors.of(context).consolePrompt;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: command,
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: 0.12),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: enabled ? 0.5 : 0.25)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                command,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(color: enabled ? color : color.withValues(alpha: 0.4)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The favorites as a reorderable list with a remove button per row.
///
/// Keeps its own copy, reports every change through [onChanged] and pops
/// itself once the last row is gone.
class _FavoritesReorderSheet extends StatefulWidget {
  final List<String> favorites;
  final ValueChanged<List<String>> onChanged;

  const _FavoritesReorderSheet({required this.favorites, required this.onChanged});

  @override
  State<_FavoritesReorderSheet> createState() => _FavoritesReorderSheetState();
}

class _FavoritesReorderSheetState extends State<_FavoritesReorderSheet> {
  late final List<String> _items = List.of(widget.favorites);

  void _commit() {
    widget.onChanged(List.of(_items));
    if (_items.isEmpty) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final TextStyle monospace =
        _monospaceStyle(context).copyWith(color: AppColors.of(context).consoleTextSent);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(l10n.console_favorites, style: theme.textTheme.titleMedium),
            trailing: IconButton(
              icon: const Icon(Icons.close),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              // Explicit handles: the default is a long press, which the console
              // already uses for the action sheet.
              buildDefaultDragHandles: false,
              itemCount: _items.length,
              // newIndex already accounts for the removed row.
              onReorderItem: (oldIndex, newIndex) {
                setState(() => _items.insert(newIndex, _items.removeAt(oldIndex)));
                _commit();
              },
              itemBuilder: (context, index) {
                final command = _items[index];
                return ListTile(
                  key: ValueKey(command),
                  leading: IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: l10n.console_removeFavorite,
                    onPressed: () {
                      setState(() => _items.removeAt(index));
                      _commit();
                    },
                  ),
                  title: Text(command, style: monospace, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: ReorderableDragStartListener(
                    index: index,
                    child: const Icon(Icons.drag_handle),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
