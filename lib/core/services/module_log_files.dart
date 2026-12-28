import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// The module's log files: what `log status` says about the current one, what
/// `vfs ls` lists beside it, and how a file is fetched over the web server.
///
/// `OvmsCommandApp::CycleLogfile` renames a full log to
/// `<path>.<yyyymmdd>-<hhmmss>`, and `ExpireLogFiles` deletes by prefix match
/// on the path. So the log files are the directory entries starting with the
/// configured name, and the glob `<path>.*` addresses exactly the archives.
class ModuleLogStatus {
  const ModuleLogStatus({
    required this.fileLogging,
    required this.path,
    required this.currentSize,
    required this.raw,
  });

  /// `File logging status: active`.
  final bool fileLogging;

  /// `Log file path`, or null for the firmware's `-`.
  final String? path;

  /// `Current size: 12.3 kB`, as printed.
  final String? currentSize;
  final String raw;
}

/// Parses the output of `OvmsCommandApp::ShowLogStatus`.
ModuleLogStatus parseLogStatus(String output) {
  String? after(String label) {
    for (final line in const LineSplitter().convert(output)) {
      final t = line.trim();
      if (t.startsWith(label)) {
        final rest = t.substring(label.length).trimLeft();
        if (!rest.startsWith(':')) continue;
        return rest.substring(1).trim();
      }
    }
    return null;
  }

  final path = after('Log file path');
  return ModuleLogStatus(
    fileLogging: after('File logging status') == 'active',
    path: path == null || path == '-' || path.isEmpty ? null : path,
    currentSize: after('Current size'),
    raw: output.trim(),
  );
}

/// Whether `sd status` reports a usable card. `Status: available` appears only
/// once it is mounted; `SD CARD is inserted` also for an unmounted card, which
/// has no files to list.
bool sdCardAvailable(String output) {
  for (final line in const LineSplitter().convert(output)) {
    if (line.trim() == 'Status: available') return true;
  }
  return false;
}

/// One line of `vfs ls`.
class VfsEntry {
  const VfsEntry({
    required this.name,
    required this.isDirectory,
    required this.isProtected,
    required this.sizeText,
    required this.size,
    required this.modified,
  });

  final String name;
  final bool isDirectory;

  /// A path `MyConfig.ProtectedPath` refuses; its size is withheld.
  final bool isProtected;

  /// The size as the module printed it: `12.3k`, `1.0M`.
  final String sizeText;

  /// The size in bytes, precise only to one decimal of the printed unit. Null
  /// for a directory or a protected entry.
  final int? size;

  /// The modification time, in the module's local time (no zone).
  final DateTime? modified;
}

final RegExp _vfsLine = RegExp(
    r'^\s*(\S+)\s+(\d{2})-([A-Za-z]{3})-(\d{4}) (\d{2}):(\d{2})\s+(.+?)\s*$');

const Map<String, int> _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};

/// Parses `vfs ls <dir>`; lines that are not entries (`Error:`, blank) are
/// skipped.
///
/// `Direntry::display` prints `"%8.8s  %17.17s  %s%s"`: size (`1234`, `12.3k`,
/// `1.0M`, `[DIR]`, `[P]`), `%d-%b-%Y %H:%M` in the module's local time, and
/// the name, `/`-suffixed for a directory.
List<VfsEntry> parseVfsListing(String output) {
  final entries = <VfsEntry>[];
  for (final line in const LineSplitter().convert(output)) {
    final m = _vfsLine.firstMatch(line);
    if (m == null) continue;
    final sizeText = m.group(1)!;
    var name = m.group(7)!;
    final isDirectory = sizeText.endsWith('[DIR]') || name.endsWith('/');
    if (name.endsWith('/')) name = name.substring(0, name.length - 1);
    final isProtected = sizeText.startsWith('[P]');
    final month = _months[m.group(3)!.toLowerCase()];
    DateTime? modified;
    if (month != null) {
      modified = DateTime(
        int.parse(m.group(4)!),
        month,
        int.parse(m.group(2)!),
        int.parse(m.group(5)!),
        int.parse(m.group(6)!),
      );
    }
    entries.add(VfsEntry(
      name: name,
      isDirectory: isDirectory,
      isProtected: isProtected,
      sizeText: sizeText,
      size: isDirectory || isProtected ? null : parseVfsSize(sizeText),
      modified: modified,
    ));
  }
  return entries;
}

/// `format_file_size` in reverse: `1234` → 1234, `12.3k` → 12595,
/// `1.0M` → 1048576. Null for anything else.
int? parseVfsSize(String text) {
  final m = RegExp(r'^(\d+(?:\.\d+)?)([kMG]?)$').firstMatch(text.trim());
  if (m == null) return null;
  final n = double.parse(m.group(1)!);
  final unit = switch (m.group(2)) {
    'k' => 1024,
    'M' => 1024 * 1024,
    'G' => 1024 * 1024 * 1024,
    _ => 1,
  };
  return (n * unit).round();
}

/// One of the module's log files: the current one or an archive of it.
class ModuleLogFile {
  const ModuleLogFile({
    required this.path,
    required this.name,
    required this.isCurrent,
    required this.entry,
  });

  /// The full path on the module.
  final String path;
  final String name;

  /// The file the module writes to, as opposed to an archive.
  final bool isCurrent;
  final VfsEntry entry;
}

/// The directory part of a module path, without the trailing slash:
/// `/sd/logs/log.txt` → `/sd/logs`.
String logDirectoryOf(String logPath) {
  final i = logPath.lastIndexOf('/');
  return i <= 0 ? '/' : logPath.substring(0, i);
}

/// The file name part: `/sd/logs/log.txt` → `log.txt`.
String logFileNameOf(String logPath) =>
    logPath.substring(logPath.lastIndexOf('/') + 1);

/// The glob that matches the archives but not the current file:
/// `/sd/logs/log.txt.*`. `vfs rm` deletes all matches at once.
String logArchiveGlob(String logPath) => '$logPath.*';

/// Whether [logPath] is on the SD card, which may be missing.
bool isOnSdCard(String logPath) =>
    logPath == '/sd' || logPath.startsWith('/sd/');

/// The log files among [entries], the listing of [logPath]'s directory: the
/// current file first, then the archives newest first (their timestamp suffix
/// sorts chronologically).
List<ModuleLogFile> logFilesOf(List<VfsEntry> entries, String logPath) {
  final dir = logDirectoryOf(logPath);
  final base = logFileNameOf(logPath);
  if (base.isEmpty) return const [];
  final files = <ModuleLogFile>[];
  for (final e in entries) {
    if (e.isDirectory || e.isProtected) continue;
    final isCurrent = e.name == base;
    if (!isCurrent && !e.name.startsWith('$base.')) continue;
    files.add(ModuleLogFile(
      path: dir == '/' ? '/${e.name}' : '$dir/${e.name}',
      name: e.name,
      isCurrent: isCurrent,
      entry: e,
    ));
  }
  files.sort((a, b) {
    if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
    return b.name.compareTo(a.name);
  });
  return files;
}

/// What one fetch came back with.
class LogFileFetchResult {
  const LogFileFetchResult({
    required this.ok,
    required this.statusCode,
    required this.message,
    this.bytes,
    this.tooLarge = false,
  });

  final bool ok;

  /// Null when nothing came back (timeout, refused socket).
  final int? statusCode;

  /// The module's own words on failure; empty on success.
  final String message;
  final Uint8List? bytes;

  /// The body passed the cap and was abandoned.
  final bool tooLarge;

  /// The module wants its password.
  bool get unauthorized => statusCode == 401 || statusCode == 403;
  bool get noAnswer => statusCode == null && !tooLarge;
}

/// Fetches a file from the module's web server; direct link only.
///
/// Two routes, chosen by the module's memory limits:
///  * File server, for paths under `http.server docroot` (default `/sd`):
///    streams off the card, behind HTTP Digest ([digestAuthorization]) with
///    user `admin`, realm `http.server auth.domain` (`ovms`) and the module
///    password. No challenge while no password is set.
///  * `/api/file`, for everything else: password as `?apikey=`, and the whole
///    file is loaded into PSRAM first; see [apiFileMaxBytes].
class ModuleLogFileFetcher {
  ModuleLogFileFetcher({
    required this.host,
    this.apiKey,
    this.docroot,
    http.Client Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? http.Client.new;

  final String host;
  final String? apiKey;

  /// The web server's document root; null when it serves no files (`http.server
  /// enable.files no`) or is unknown, and then everything uses `/api/file`.
  final String? docroot;
  final http.Client Function() _clientFactory;

  /// The user the firmware writes into its digest file
  /// (`UpdateGlobalAuthFile`).
  static const String digestUser = 'admin';

  /// Size limit for `/api/file`, checked against the listing and during the
  /// fetch.
  ///
  /// The firmware holds the file three times in PSRAM (`load_file`,
  /// `PageContext::print` by value, `mg_send_http_chunk`) with unchecked
  /// allocations, so too large a file reboots the module. Of 4 MB PSRAM about
  /// 1 MB is safe, the default `log file.maxsize`; the limit is slightly higher
  /// because listed sizes are rounded to one decimal.
  static const int apiFileMaxBytes = 1280 * 1024;

  /// Size limit for the file-server route, where only the phone has to hold the
  /// file.
  static const int streamedMaxBytes = 16 * 1024 * 1024;

  /// The URI the file server serves [path] under, or null when the path is
  /// not under the document root: `/sd/logs/log.txt` → `/logs/log.txt`.
  String? fileServerPath(String path) {
    var root = docroot;
    if (root == null || root.isEmpty) return null;
    while (root!.length > 1 && root.endsWith('/')) {
      root = root.substring(0, root.length - 1);
    }
    if (root == '/') return path.startsWith('/') ? path : null;
    if (!path.startsWith('$root/')) return null;
    return path.substring(root.length);
  }

  /// Whether [path] is streamed, so that only the phone's limit applies.
  bool servesStreamed(String path) => fileServerPath(path) != null;

  /// The limit for a fetch of [path] when none is given.
  int maxBytesFor(String path) =>
      servesStreamed(path) ? streamedMaxBytes : apiFileMaxBytes;

  /// Fetches [path]. [onProgress] is called with `(0, total)` before the first
  /// chunk, then after every chunk with the bytes so far. The total is
  /// `Content-Length`, else [expectedBytes] from the listing (the file server
  /// answers chunked), else null.
  Future<LogFileFetchResult> fetch(
    String path, {
    int? maxBytes,
    Duration timeout = const Duration(seconds: 60),
    int? expectedBytes,
    void Function(int received, int? total)? onProgress,
  }) async {
    final rel = fileServerPath(path);
    final client = _clientFactory();
    try {
      if (rel != null) {
        return await _fetchStreamed(
            client, Uri.http(host, rel), maxBytes ?? streamedMaxBytes, timeout,
            expectedBytes: expectedBytes, onProgress: onProgress);
      }
      return await _fetchApiFile(
          client, path, maxBytes ?? apiFileMaxBytes, timeout,
          expectedBytes: expectedBytes, onProgress: onProgress);
    } on TimeoutException {
      traceLog('MODULE', '  -> no answer from the module');
      return const LogFileFetchResult(
          ok: false, statusCode: null, message: 'No answer from the module');
    } catch (e) {
      // Never `$e`: a ClientException prints its URI, and `/api/file` carries
      // the module password in the query.
      final reason = transportErrorText(e);
      traceLog('MODULE', '  -> failed: $reason');
      return LogFileFetchResult(ok: false, statusCode: null, message: reason);
    } finally {
      client.close();
    }
  }

  /// `GET <uri>` off the document root. A module with a password answers the
  /// first request with the digest challenge and the second with the file, or
  /// with another 401 if the password is wrong.
  Future<LogFileFetchResult> _fetchStreamed(http.Client client, Uri uri,
      int maxBytes, Duration timeout,
      {int? expectedBytes,
      void Function(int received, int? total)? onProgress}) async {
    traceLog('MODULE', 'GET ${uri.path} (file server)');
    var response = await client.send(_get(uri)).timeout(timeout);
    if (response.statusCode == 401) {
      final challenge = response.headers['www-authenticate'];
      await response.stream.drain<void>().catchError((_) {});
      final key = apiKey;
      final authorization = challenge == null || key == null || key.isEmpty
          ? null
          : digestAuthorization(
              challenge: challenge,
              method: 'GET',
              uri: uri.path,
              username: digestUser,
              password: key,
            );
      if (authorization == null) {
        traceLog('MODULE', '  -> 401 (${challenge == null ? 'no challenge' : 'no password to answer with'})');
        return const LogFileFetchResult(
            ok: false, statusCode: 401, message: 'Unauthorized');
      }
      traceLog('MODULE', '  -> 401, answering the digest challenge');
      final request = _get(uri)..headers['Authorization'] = authorization;
      response = await client.send(request).timeout(timeout);
      if (response.statusCode == 401) {
        traceLog('MODULE', '  -> 401 again: wrong password');
        return const LogFileFetchResult(
            ok: false, statusCode: 401, message: 'Unauthorized');
      }
    }
    return _readBody(response, maxBytes, timeout,
        checkLoginPage: false,
        expectedBytes: expectedBytes,
        onProgress: onProgress);
  }

  Future<LogFileFetchResult> _fetchApiFile(http.Client client, String path,
      int maxBytes, Duration timeout,
      {int? expectedBytes,
      void Function(int received, int? total)? onProgress}) async {
    final query = <String, String>{
      'path': path,
      if (apiKey != null && apiKey!.isNotEmpty) 'apikey': apiKey!,
    };
    final uri = Uri.http(host, '/api/file', query);
    traceLog('MODULE', 'GET /api/file?path=$path '
        '(${apiKey != null && apiKey!.isNotEmpty ? 'with' : 'without'} apikey)');
    final response = await client.send(_get(uri)).timeout(timeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      return LogFileFetchResult(
        ok: false,
        statusCode: response.statusCode,
        message: 'Unauthorized',
      );
    }
    return _readBody(response, maxBytes, timeout,
        checkLoginPage: true,
        expectedBytes: expectedBytes,
        onProgress: onProgress);
  }

  /// A `GET` on a connection of its own, with the relay's secret when [host] is
  /// the loopback relay. The relay checks only a connection's first request
  /// head, so the two digest requests must not share a connection.
  http.Request _get(Uri uri) => http.Request('GET', uri)
    ..persistentConnection = false
    ..headers.addAll(WifiConnectService.relayHeadersFor(host));

  Future<LogFileFetchResult> _readBody(http.StreamedResponse response,
      int maxBytes, Duration timeout,
      {required bool checkLoginPage,
      int? expectedBytes,
      void Function(int received, int? total)? onProgress}) async {
    final builder = BytesBuilder(copy: false);
    var tooLarge = false;
    final declared = response.contentLength;
    final total = declared != null && declared > 0 ? declared : expectedBytes;
    onProgress?.call(0, total);
    await for (final chunk in response.stream.timeout(timeout)) {
      builder.add(chunk);
      onProgress?.call(builder.length, total);
      if (builder.length > maxBytes) {
        tooLarge = true;
        break;
      }
    }
    if (tooLarge) {
      traceLog('MODULE', '  -> abandoned past $maxBytes bytes');
      return const LogFileFetchResult(
        ok: false,
        statusCode: 200,
        message: 'File too large',
        tooLarge: true,
      );
    }
    final bytes = builder.takeBytes();
    if (response.statusCode != 200) {
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      traceLog('MODULE', '  -> HTTP ${response.statusCode}: ${_firstLine(text)}');
      return LogFileFetchResult(
        ok: false,
        statusCode: response.statusCode,
        message: text.isEmpty ? 'HTTP ${response.statusCode}' : text,
      );
    }
    // Current firmware sends its login form with a 403, caught above; this is
    // for builds that send it with a 200. The file server never serves the
    // form.
    if (checkLoginPage && looksLikeLoginPage(bytes)) {
      traceLog('MODULE', '  -> login form');
      return const LogFileFetchResult(
        ok: false,
        statusCode: 401,
        message: 'Unauthorized',
      );
    }
    traceLog('MODULE', '  -> ${bytes.length} bytes');
    return LogFileFetchResult(
      ok: true,
      statusCode: 200,
      message: '',
      bytes: bytes,
    );
  }

  /// Whether [bytes] is the firmware's login form (`HandleLogin`): an HTML
  /// `<form>` posting back to the requested URI, never to `/login`, with
  /// `username` and `password` fields. Only the head is checked, so a log
  /// quoting a form does not match.
  static bool looksLikeLoginPage(Uint8List bytes) {
    final head = utf8
        .decode(bytes.sublist(0, bytes.length < 4096 ? bytes.length : 4096),
            allowMalformed: true)
        .trimLeft();
    return head.startsWith('<') &&
        head.contains('<form') &&
        head.contains('name="password"');
  }

  static String _firstLine(String text) {
    final line = const LineSplitter().convert(text).firstWhere(
          (l) => l.trim().isNotEmpty,
          orElse: () => '<no output>',
        );
    return line.length > 120 ? '${line.substring(0, 120)}…' : line;
  }
}

/// The `name=value` and `name="value"` pairs of a `Digest …` header.
Map<String, String> parseDigestParams(String header) {
  final params = <String, String>{};
  final body = header.trim().replaceFirst(RegExp(r'^Digest\s+', caseSensitive: false), '');
  for (final m in RegExp(r'(\w+)\s*=\s*(?:"([^"]*)"|([^,\s]*))').allMatches(body)) {
    params[m.group(1)!.toLowerCase()] = m.group(2) ?? m.group(3) ?? '';
  }
  return params;
}

/// Answers a `WWW-Authenticate: Digest …` challenge the way mongoose checks it
/// (`mg_mkmd5resp`, RFC 2617 with `qop=auth`); null when [challenge] is not
/// one.
///
///     HA1      = MD5(username:realm:password)   (the line in .htpasswd)
///     HA2      = MD5(method:uri)
///     response = MD5(HA1:nonce:nc:cnonce:qop:HA2)
///
/// [uri] must be the request target as sent on the wire, query included: the
/// server hashes that, not the header's copy. `qop`, `nc` and `cnonce` are
/// required. The nonce is valid for an hour.
String? digestAuthorization({
  required String challenge,
  required String method,
  required String uri,
  required String username,
  required String password,
  String? cnonce,
}) {
  if (!challenge.trimLeft().toLowerCase().startsWith('digest')) return null;
  final params = parseDigestParams(challenge);
  final realm = params['realm'];
  final nonce = params['nonce'];
  if (realm == null || nonce == null) return null;
  String md5Hex(String text) => md5.convert(utf8.encode(text)).toString();
  const nc = '00000001';
  final cn = cnonce ??
      List.generate(8, (_) => Random.secure().nextInt(256))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
  final ha1 = md5Hex('$username:$realm:$password');
  final ha2 = md5Hex('$method:$uri');
  final response = md5Hex('$ha1:$nonce:$nc:$cn:auth:$ha2');
  return 'Digest username="$username", realm="$realm", nonce="$nonce", '
      'uri="$uri", qop=auth, nc=$nc, cnonce="$cn", response="$response"';
}
