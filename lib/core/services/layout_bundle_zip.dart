/// The layout editor's export: a ZIP with `layout.json` and, for a vehicle with
/// its own photos, `top_view.<ext>` and `side_view.<ext>`.
///
/// An import is untrusted and gets the backup import's checks
/// (`config_backup_zip.dart`): central directory first, bounded inflate, image
/// headers probed. The inflate runs on its own isolate, since even a legitimate
/// 8 MiB photo would stall the UI.
library;

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/services/config_backup_zip.dart';

const String kLayoutBundleDocumentEntry = 'layout.json';
const String kLayoutBundleTopPrefix = 'top_view';
const String kLayoutBundleSidePrefix = 'side_view';

/// The export writes at most three entries.
const int kLayoutBundleMaxEntries = 16;

/// Limit for the whole file: layout and two photos at their limits plus ZIP
/// overhead. Checked before the file is read.
const int kLayoutBundleMaxFileBytes =
    kBackupMaxDocumentBytes + 2 * kBackupMaxImageBytes + (1 << 20);

/// Why a bundle was refused; for the log only, the editor shows one generic
/// message.
class LayoutBundleException implements Exception {
  const LayoutBundleException(this.reason);
  final String reason;

  @override
  String toString() => 'LayoutBundleException: $reason';
}

/// One photo out of a bundle.
class LayoutBundleImage {
  const LayoutBundleImage(this.bytes, this.extension);

  final Uint8List bytes;

  /// `.png`, `.jpg`, …, or empty when the entry had no plain extension. Only
  /// used to name the file; the engine reads the header.
  final String extension;
}

/// A bundle that passed every check.
class LayoutBundle {
  const LayoutBundle({required this.layout, this.top, this.side});

  final Map<String, dynamic> layout;
  final LayoutBundleImage? top;
  final LayoutBundleImage? side;
}

/// Reads and checks a bundle: inflate on a background isolate, image headers on
/// this one (the engine's decoder is not available on another).
///
/// Throws [LayoutBundleException] or [ConfigBackupFormatException]. A single
/// unusable image refuses the whole bundle: the layout was placed on that
/// photo.
Future<LayoutBundle> decodeLayoutBundle(
  Uint8List bytes, {
  ImageDimensionProbe probe = probeImageDimensions,
}) async {
  final bundle = await _extractOnIsolate(bytes);
  for (final image in [bundle.top, bundle.side]) {
    if (image == null) continue;
    final dimensions = await probe(image.bytes);
    if (dimensions == null || !imageDimensionsAcceptable(dimensions)) {
      throw const LayoutBundleException('image not acceptable');
    }
  }
  return bundle;
}

/// Not inlined above: a closure sent to an isolate carries its context, and
/// this one's holds only [bytes].
Future<LayoutBundle> _extractOnIsolate(Uint8List bytes) =>
    Isolate.run(() => extractLayoutBundle(bytes));

/// The synchronous half of [decodeLayoutBundle], safe to run on any isolate.
LayoutBundle extractLayoutBundle(Uint8List bytes) {
  if (bytes.length > kLayoutBundleMaxFileBytes) {
    throw const LayoutBundleException('file too large');
  }
  if (!looksLikeZip(bytes)) {
    throw const LayoutBundleException('not a ZIP');
  }

  final directory = ZipDirectory();
  try {
    directory.read(InputMemoryStream(bytes));
  } catch (e) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.corrupt, '$e');
  }
  final headers = directory.fileHeaders;
  if (headers.length > kLayoutBundleMaxEntries) {
    throw LayoutBundleException('${headers.length} entries');
  }

  ZipFileHeader? document;
  ZipFileHeader? top;
  ZipFileHeader? side;
  for (final header in headers) {
    final name = header.filename;
    // The export writes flat names only.
    if (name.contains('/') || name.contains('\\')) continue;
    if (name == kLayoutBundleDocumentEntry) {
      document ??= header;
    } else if (name.startsWith(kLayoutBundleTopPrefix)) {
      top ??= header;
    } else if (name.startsWith(kLayoutBundleSidePrefix)) {
      side ??= header;
    }
  }
  if (document == null) {
    throw const LayoutBundleException('layout.json not found');
  }

  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(extractZipEntryBounded(document,
        kBackupMaxDocumentBytes, ConfigBackupFormatError.documentTooLarge)));
  } on FormatException catch (e) {
    throw LayoutBundleException('layout.json unreadable: ${e.message}');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const LayoutBundleException('layout.json is not an object');
  }

  LayoutBundleImage? image(ZipFileHeader? header) {
    if (header == null) return null;
    final data = extractZipEntryBounded(
        header, kBackupMaxImageBytes, ConfigBackupFormatError.archiveTooLarge);
    if (data.isEmpty) throw const LayoutBundleException('empty image');
    return LayoutBundleImage(data, _plainExtension(header.filename));
  }

  return LayoutBundle(layout: decoded, top: image(top), side: image(side));
}

final RegExp _plainExtensionPattern = RegExp(r'^\.[A-Za-z0-9]{1,8}$');

String _plainExtension(String name) {
  final extension = p.extension(name);
  return _plainExtensionPattern.hasMatch(extension)
      ? extension.toLowerCase()
      : '';
}
