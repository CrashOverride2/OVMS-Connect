import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:ovms_connect/core/utils/app_log.dart';

/// Hands an in-memory file to the user: a save dialog on the desktop, the
/// documents directory plus the share sheet on a phone.
///
/// Returns the file name written, or null when the save dialog was dismissed.
/// A share sheet closed without a target still leaves the file written.
Future<String?> exportBytes(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
  required String subject,
  String? text,
  List<String> extensions = const [],
}) async {
  String? savePath;
  final canShowSaveDialog = !(Platform.isAndroid || Platform.isIOS);
  if (canShowSaveDialog) {
    try {
      final location = await getSaveLocation(
        suggestedName: fileName,
        acceptedTypeGroups: [
          if (extensions.isNotEmpty)
            XTypeGroup(
                label: extensions.first.toUpperCase(),
                extensions: extensions,
                mimeTypes: [mimeType]),
        ],
      );
      if (location == null) return null;
      savePath = location.path;
    } catch (e) {
      // Best effort; fall back to the documents directory below.
      appLog('exportBytes: save dialog failed: $e');
    }
  }
  savePath ??= p.join((await getApplicationDocumentsDirectory()).path, fileName);
  await File(savePath).writeAsBytes(bytes, flush: true);
  if (!context.mounted) return p.basename(savePath);

  if (Platform.isAndroid || Platform.isIOS) {
    try {
      final renderBox = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(
        files: [XFile(savePath, mimeType: mimeType)],
        subject: subject,
        text: text,
        sharePositionOrigin: renderBox != null
            ? renderBox.localToGlobal(Offset.zero) & renderBox.size
            : const Rect.fromLTWH(0, 0, 0, 0),
      ));
    } catch (e) {
      appLog('exportBytes: share failed: $e');
    }
  }
  return p.basename(savePath);
}
