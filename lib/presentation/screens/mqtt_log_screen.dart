import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ovms_connect/core/services/mqtt_logger.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';

class MqttLogScreen extends StatefulWidget {
  const MqttLogScreen({super.key});

  @override
  State<MqttLogScreen> createState() => _MqttLogScreenState();
}

class _MqttLogScreenState extends State<MqttLogScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _autoScroll = true;

  /// Limits redraws: the logger reports every line on its own, many a second
  /// while a module is chatty.
  static const Duration _refreshInterval = Duration(milliseconds: 150);
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    OvmsMqttLogger.version.addListener(_onNewEntry);
  }

  @override
  void dispose() {
    OvmsMqttLogger.version.removeListener(_onNewEntry);
    _refreshTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onNewEntry() {
    if (!mounted || _refreshTimer != null) return;
    _refreshTimer = Timer(_refreshInterval, () {
      _refreshTimer = null;
      if (!mounted) return;
      setState(() {});
      if (_autoScroll) _scrollToBottom();
    });
  }

  /// Jumps, not animates: an animation would never finish within one
  /// [_refreshInterval].
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _copyAll(BuildContext context) {
    final text = OvmsMqttLogger.exportAsText();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.mqttLog_copied)),
    );
  }

  /// [buttonContext] is the share button's: an iPad needs an anchor for the
  /// share popover.
  Future<void> _shareLogFile(BuildContext buttonContext) async {
    final path = OvmsMqttLogger.logFilePath;
    final messenger = ScaffoldMessenger.of(buttonContext);
    if (path == null || !File(path).existsSync()) {
      messenger.showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(buttonContext)!.mqttLog_noFile)),
      );
      return;
    }
    final box = buttonContext.findRenderObject();
    final origin = box is RenderBox && box.hasSize
        ? box.localToGlobal(Offset.zero) & box.size
        : null;
    // Buffered lines must be on disk before sharing.
    await OvmsMqttLogger.flush();
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        subject: 'OVMS MQTT log',
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final entries = OvmsMqttLogger.entries;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.mqttLog_title),
        actions: [
          IconButton(
            icon: Icon(
              _autoScroll ? Icons.vertical_align_bottom : Icons.pause,
              color: _autoScroll
                  ? AppColors.accentPrimary
                  : AppColors.textTertiary,
            ),
            tooltip: _autoScroll
                ? l10n.mqttLog_autoScrollOn
                : l10n.mqttLog_autoScrollOff,
            onPressed: () {
              setState(() => _autoScroll = !_autoScroll);
              if (_autoScroll) _scrollToBottom();
            },
          ),
          IconButton(
            icon: const Icon(Icons.copy_outlined),
            tooltip: l10n.mqttLog_copyAll,
            onPressed: () => _copyAll(context),
          ),
          if (OvmsMqttLogger.diagnosticsEnabled)
            Builder(
              builder: (buttonContext) => IconButton(
                icon: const Icon(Icons.ios_share),
                tooltip: l10n.mqttLog_shareFile,
                onPressed: () => _shareLogFile(buttonContext),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.mqttLog_clear,
            onPressed: () {
              OvmsMqttLogger.clear();
              setState(() {});
            },
          ),
        ],
      ),
      body: entries.isEmpty
          ? Center(
              child: Text(
                l10n.mqttLog_empty,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            )
          : NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification is UserScrollNotification) {
                  final atBottom = _scrollController.hasClients &&
                      _scrollController.position.pixels >=
                          _scrollController.position.maxScrollExtent - 40;
                  if (_autoScroll != atBottom) {
                    setState(() => _autoScroll = atBottom);
                  }
                }
                return false;
              },
              child: ListView.builder(
                controller: _scrollController,
                padding: withBottomSystemInset(
                    context, const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return _LogEntryTile(entry: entry);
                },
              ),
            ),
    );
  }
}

class _LogEntryTile extends StatelessWidget {
  final MqttLogEntry entry;

  const _LogEntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isError = entry.message.toLowerCase().contains('error') ||
        entry.message.toLowerCase().contains('failed') ||
        entry.message.toLowerCase().contains('timeout');
    final isConnected = entry.message.contains('Connected successfully') ||
        entry.message.contains('Connection stable');
    final isDisconnect = entry.message.contains('onDisconnected') ||
        entry.message.contains('tearing down') ||
        entry.message.contains('disconnect');

    final messageColor = isError
        ? AppColors.danger
        : isConnected
            ? AppColors.accentPrimary
            : isDisconnect
                ? AppColors.warning
                : theme.textTheme.bodySmall?.color;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              entry.timeLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'RobotoMono',
                color: AppColors.textTertiary,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              entry.message,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'RobotoMono',
                color: messageColor,
                fontSize: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
