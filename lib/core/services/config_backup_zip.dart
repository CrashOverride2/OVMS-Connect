/// The local backup file: a ZIP with `backup.json` and, if included, the user's
/// vehicle images under `images/`. A bare `.json` (as the server's profile page
/// hands out) is accepted on import too, told apart by its first bytes.
///
/// Imports are untrusted: a small ZIP can expand to gigabytes. So all limits
/// are checked against the central directory before anything is inflated, and
/// since those sizes may lie, the inflate itself stops at the limit. The
/// archive package's own inflate is unusable: it returns only the complete
/// output.
library;

import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' show min;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';

import 'package:ovms_connect/core/models/config_backup.dart';

const String kBackupDocumentEntry = 'backup.json';
const String kBackupImagesPrefix = 'images/';

/// Limit per image; a larger one is left out of the backup.
const int kBackupMaxImageBytes = 8 << 20;

/// Limit for all images together; the largest are dropped first.
const int kBackupMaxTotalImageBytes = 32 << 20;

/// Limit for `backup.json`, in both directions.
const int kBackupMaxDocumentBytes = 2 << 20;

/// More entries than this is not a backup of this app.
const int kBackupMaxZipEntries = 64;

/// The sum of the declared uncompressed sizes, checked before inflating.
const int kBackupMaxClaimedTotalBytes = 40 << 20;

/// Guards against an OOM on first display: a 30000×30000 PNG is small on disk
/// and ~3.6 GB decoded.
const int kBackupMaxImagePixels = 25000000;
const int kBackupMaxImageEdge = 8192;

/// Input chunk size for zlib. Bounds the output between two limit checks to
/// about 4 MiB (DEFLATE's maximum ratio is ~1032:1).
const int _kInflateChunkBytes = 4096;

/// Reads width and height from an image's header without decoding the pixels.
/// Null when the engine does not recognise the bytes as an image.
typedef ImageDimensionProbe = Future<(int, int)?> Function(Uint8List bytes);

/// The engine's own header parser; injectable (see [ImageDimensionProbe]) for
/// tests.
Future<(int, int)?> probeImageDimensions(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return (descriptor.width, descriptor.height);
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
}

bool imageDimensionsAcceptable((int, int) dimensions) {
  final (width, height) = dimensions;
  if (width <= 0 || height <= 0) return false;
  if (width > kBackupMaxImageEdge || height > kBackupMaxImageEdge) return false;
  return width * height <= kBackupMaxImagePixels;
}

/// Whether [bytes] look like a ZIP archive (`PK\x03\x04`).
bool looksLikeZip(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x50 &&
    bytes[1] == 0x4B &&
    bytes[2] == 0x03 &&
    bytes[3] == 0x04;

String mimeTypeForImageExtension(String extension) {
  switch (extension.toLowerCase()) {
    case '.png':
      return 'image/png';
    case '.jpg':
    case '.jpeg':
      return 'image/jpeg';
    case '.webp':
      return 'image/webp';
    case '.gif':
      return 'image/gif';
    case '.bmp':
      return 'image/bmp';
    case '.heic':
      return 'image/heic';
    default:
      return 'application/octet-stream';
  }
}

/// Builds the ZIP. Every asset must carry its [ConfigBackupAsset.data].
Uint8List encodeBackupZip(ConfigBackupPayload payload) {
  final archive = Archive();
  final document = utf8.encode(jsonEncode(payload.toJson()));
  archive.addFile(ArchiveFile.bytes(kBackupDocumentEntry, document));
  for (final asset in payload.assets.values) {
    final data = asset.data;
    if (data == null) {
      throw StateError('asset ${asset.file} has no data to write');
    }
    archive.addFile(ArchiveFile.bytes(asset.file, data));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// Parses a backup file (ZIP or bare JSON) into a payload whose assets carry
/// their bytes.
///
/// Images that fail the header check are dropped and their vehicle listed in
/// `imagesOmitted`. Every structural problem throws a
/// [ConfigBackupFormatException], never a raw [FormatException].
Future<ConfigBackupPayload> decodeBackupBytes(
  Uint8List bytes, {
  ImageDimensionProbe probe = probeImageDimensions,
}) async {
  if (!looksLikeZip(bytes)) {
    return _decodeBareDocument(bytes);
  }

  // 1. The central directory alone, before any block is inflated.
  final directory = ZipDirectory();
  try {
    directory.read(InputMemoryStream(bytes));
  } catch (e) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.corrupt, '$e');
  }
  final headers = directory.fileHeaders;
  if (headers.length > kBackupMaxZipEntries) {
    throw ConfigBackupFormatException(
        ConfigBackupFormatError.tooManyEntries, '${headers.length} entries');
  }

  var documentHeaders = 0;
  var claimedTotal = 0;
  final entries = <String, ZipFileHeader>{};
  for (final header in headers) {
    final name = header.filename;
    final isDirectory = name.endsWith('/');
    if (!_isAllowedEntryName(name) && !isDirectory) {
      throw ConfigBackupFormatException(ConfigBackupFormatError.badEntryName, name);
    }
    // A unix symlink is not part of a backup.
    if ((header.versionMadeBy >> 8) == 3 &&
        ((header.externalFileAttributes >> 16) & 0xF000) == 0xA000) {
      throw ConfigBackupFormatException(ConfigBackupFormatError.badEntryName, name);
    }
    final claimed = header.uncompressedSize;
    if (name == kBackupDocumentEntry) {
      documentHeaders++;
      if (claimed > kBackupMaxDocumentBytes) {
        throw const ConfigBackupFormatException(ConfigBackupFormatError.documentTooLarge);
      }
    }
    // An image over its own limit is skipped below, but still counts towards
    // the archive total.
    claimedTotal += claimed;
    if (claimedTotal > kBackupMaxClaimedTotalBytes) {
      throw const ConfigBackupFormatException(ConfigBackupFormatError.archiveTooLarge);
    }
    if (!isDirectory) entries[name] = header;
  }
  if (documentHeaders != 1) {
    throw const ConfigBackupFormatException(ConfigBackupFormatError.missingDocument);
  }

  // 2. Inflate each wanted entry on its own, stopping at the limit.
  final documentBytes = extractZipEntryBounded(entries[kBackupDocumentEntry]!,
      kBackupMaxDocumentBytes, ConfigBackupFormatError.documentTooLarge);
  final payload = _parseDocument(documentBytes);

  final assets = <String, ConfigBackupAsset>{};
  final dropped = <String>{};
  var inflatedTotal = documentBytes.length;
  for (final entry in payload.assets.entries) {
    final id = entry.key;
    final asset = entry.value;
    final header = entries[asset.file];
    if (header == null || !asset.file.startsWith(kBackupImagesPrefix)) {
      dropped.add(id);
      continue;
    }
    if (header.uncompressedSize > kBackupMaxImageBytes) {
      dropped.add(id);
      continue;
    }
    final data = extractZipEntryBounded(header, kBackupMaxImageBytes, ConfigBackupFormatError.archiveTooLarge);
    inflatedTotal += data.length;
    if (inflatedTotal > kBackupMaxClaimedTotalBytes) {
      throw const ConfigBackupFormatException(ConfigBackupFormatError.archiveTooLarge);
    }
    final dimensions = await probe(data);
    if (dimensions == null || !imageDimensionsAcceptable(dimensions)) {
      dropped.add(id);
      continue;
    }
    assets[id] = asset.withData(data);
  }

  final withData = ConfigBackupPayload(
    schemaVersion: payload.schemaVersion,
    meta: payload.meta,
    settings: payload.settings,
    vehicles: payload.vehicles,
    activeVehicleId: payload.activeVehicleId,
    commands: payload.commands,
    assets: {...assets, for (final id in dropped) id: payload.assets[id]!},
    imagesOmitted: payload.imagesOmitted,
    settingsOmitted: payload.settingsOmitted,
  );
  return withData.withoutAssets(dropped);
}

bool _isAllowedEntryName(String name) {
  if (name == kBackupDocumentEntry) return true;
  if (!name.startsWith(kBackupImagesPrefix)) return false;
  final rest = name.substring(kBackupImagesPrefix.length);
  if (rest.isEmpty) return false;
  if (rest.contains('/') || rest.contains('\\')) return false;
  if (rest == '.' || rest == '..' || rest.contains('..')) return false;
  return true;
}

/// The bytes of one entry; throws a [ConfigBackupFormatException] with [error]
/// as soon as they would pass [limit].
///
/// A deflated entry is fed to zlib a few KiB at a time and the output counted
/// as it arrives. Also used for the layout editor's bundle.
Uint8List extractZipEntryBounded(ZipFileHeader header, int limit, ConfigBackupFormatError error) {
  final file = header.file;
  if (file == null) {
    throw const ConfigBackupFormatException(ConfigBackupFormatError.corrupt);
  }
  // This app never encrypts (flag bit 0); the decoder would try a password it
  // does not have.
  if ((file.flags & 0x1) != 0) {
    throw ConfigBackupFormatException(
        ConfigBackupFormatError.corrupt, 'encrypted entry ${header.filename}');
  }
  final Uint8List raw;
  try {
    raw = file.getStream(decompress: false).toUint8List();
  } catch (e) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.corrupt, '$e');
  }
  switch (file.compressionMethod) {
    case CompressionType.none:
      if (raw.length > limit) throw ConfigBackupFormatException(error);
      return Uint8List.fromList(raw);
    case CompressionType.deflate:
      return _inflateBounded(raw, limit, error);
    default:
      throw ConfigBackupFormatException(
          ConfigBackupFormatError.corrupt, 'compression ${file.compressionMethod.name}');
  }
}

Uint8List _inflateBounded(Uint8List compressed, int limit, ConfigBackupFormatError error) {
  final output = _BoundedSink(limit, error);
  final inflater = io.ZLibDecoder(raw: true).startChunkedConversion(output);
  var closed = false;
  try {
    for (var offset = 0; offset < compressed.length; offset += _kInflateChunkBytes) {
      final end = min(offset + _kInflateChunkBytes, compressed.length);
      inflater.add(Uint8List.sublistView(compressed, offset, end));
    }
    inflater.close();
    closed = true;
  } on ConfigBackupFormatException {
    rethrow;
  } catch (e) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.corrupt, '$e');
  } finally {
    if (!closed) {
      // Abandoned mid-stream: closing only releases the filter, and what it
      // still flushes is dropped.
      output.abandoned = true;
      try {
        inflater.close();
      } catch (_) {
        // The stream was already refused.
      }
    }
  }
  return output.takeBytes();
}

/// Collects inflated output and throws on the piece that would pass the limit,
/// which stops the inflate.
class _BoundedSink implements Sink<List<int>> {
  _BoundedSink(this.limit, this.error);

  final int limit;
  final ConfigBackupFormatError error;
  final BytesBuilder _out = BytesBuilder(copy: false);
  bool abandoned = false;

  @override
  void add(List<int> data) {
    if (abandoned) return;
    if (_out.length + data.length > limit) {
      throw ConfigBackupFormatException(error);
    }
    _out.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _out.takeBytes();
}

ConfigBackupPayload _decodeBareDocument(Uint8List bytes) {
  if (bytes.length > kBackupMaxDocumentBytes) {
    throw const ConfigBackupFormatException(ConfigBackupFormatError.documentTooLarge);
  }
  // A bare document carries no assets, so references to any are nulled.
  final payload = _parseDocument(bytes);
  return payload.stripAssets();
}

ConfigBackupPayload _parseDocument(Uint8List bytes) {
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(bytes));
  } catch (e) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.notABackup, '$e');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const ConfigBackupFormatException(ConfigBackupFormatError.notABackup);
  }
  final version = decoded['schemaVersion'];
  if (version is int && version > kConfigBackupSchemaVersion) {
    throw ConfigBackupFormatException(ConfigBackupFormatError.tooNew, 'schemaVersion $version');
  }
  return ConfigBackupPayload.fromJson(decoded);
}
