/// Opt-in upload of a configuration snapshot when the app goes to background.
///
/// A mutation only sets a persisted dirty flag; the upload runs on `paused`, or
/// on the next start if the session ended first. The two hooks are external
/// listeners, so neither provider's notifications change (pinned by the rebuild
/// tests). They also fire on connection changes, so the flush compares
/// `contentDigest` with the last accepted upload and sends only on a
/// difference.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/config_backup_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/config_backup_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Why the last automatic upload failed; persisted for the backup screen. A
/// server without the API (404) or with it disabled (403
/// `config_backups_disabled`) is not a failure; it is not asked again this
/// session.
enum AutoBackupFailure {
  /// 422: the server rejects the document. Only a server or app update helps.
  refused,

  /// 413: the account's backup storage is full; the user can free it.
  storageFull,

  /// The server was not reached or did not answer in time.
  unreachable,

  other,
}

/// Notifies only for what the backup screen shows: [lastUploadAt] and
/// [lastFailure].
class AutoBackupScheduler extends ChangeNotifier {
  AutoBackupScheduler({
    required SharedPreferences prefs,
    required OvmsDataProvider provider,
    required AppSettingsProvider settings,
    required this.backupService,
    ConfigBackupUploader Function()? uploaderFactory,
    bool Function()? serverSupportsBackups,
    Future<String?> Function()? readApiKey,
  })  : _prefs = prefs,
        _provider = provider,
        _settings = settings,
        _uploaderFactory = uploaderFactory ?? ConfigBackupApiService.new,
        _serverSupportsBackups = serverSupportsBackups ?? (() => ServerProfile.isPyovms.value),
        _readApiKey = readApiKey ?? SecureCredentialStore.readApiKey;

  /// Survives the process: cleared only after a 200/201 or an unchanged digest.
  static const String prefsKeyDirty = 'config_backup_dirty';

  /// `contentDigest` of the last snapshot the server accepted.
  static const String prefsKeyLastUploadedDigest = 'config_backup_last_uploaded_digest';

  /// ISO-8601 UTC instant of the last upload the server accepted (200/201).
  static const String prefsKeyLastUploadAt = 'config_backup_last_upload_at';

  /// `AutoBackupFailure.name` of the last failed attempt; removed by the next
  /// success.
  static const String prefsKeyLastFailure = 'config_backup_last_failure';

  static const String _prefsKeyServer = 'mqtt_server';

  final SharedPreferences _prefs;
  final OvmsDataProvider _provider;
  final AppSettingsProvider _settings;
  final ConfigBackupService backupService;
  final ConfigBackupUploader Function() _uploaderFactory;
  final bool Function() _serverSupportsBackups;
  final Future<String?> Function() _readApiKey;

  bool _dirty = false;
  int _dirtyGeneration = 0;
  String _lastSeenDeviceName = '';

  /// Address of the server that answered 404/403 this session; not asked again
  /// until the address changes.
  String? _serverWithoutApi;
  int _suspendDepth = 0;
  int _lastStructuralRevision = 0;
  bool _flushInFlight = false;
  bool _started = false;
  bool _disposed = false;

  bool get isDirty => _dirty;

  /// When the server last accepted a snapshot from this device, or null.
  DateTime? get lastUploadAt {
    final raw = _prefs.getString(prefsKeyLastUploadAt);
    return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
  }

  /// Why the last attempt failed, or null once one has succeeded since.
  AutoBackupFailure? get lastFailure {
    final raw = _prefs.getString(prefsKeyLastFailure);
    for (final failure in AutoBackupFailure.values) {
      if (failure.name == raw) return failure;
    }
    return null;
  }

  /// Attaches the listeners once both providers have published their initial
  /// state (which must not count as a change), then flushes what the last
  /// session left behind.
  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    await _provider.initializationComplete;
    await _settings.initializationComplete;
    if (_disposed) return;
    _lastStructuralRevision = _provider.structuralRevision;
    _lastSeenDeviceName = _settings.backupDeviceName;
    _dirty = _prefs.getBool(prefsKeyDirty) ?? false;
    _settings.addListener(_onSettingsChanged);
    _provider.addListener(_onProviderChanged);
    await flushIfDirty();
  }

  void _onSettingsChanged() {
    if (_settings.backupDeviceName != _lastSeenDeviceName) {
      _lastSeenDeviceName = _settings.backupDeviceName;
      // The name is in `meta`, outside the digest, and the server renames only
      // on an upload: drop the digest so the next flush sends once. The
      // server's minimum-interval check does not apply to a new name.
      unawaited(_prefs.remove(prefsKeyLastUploadedDigest));
    }
    markDirty();
  }

  void _onProviderChanged() {
    final revision = _provider.structuralRevision;
    if (revision == _lastStructuralRevision) return; // an MQTT message
    _lastStructuralRevision = revision;
    markDirty();
  }

  void markDirty() {
    if (_suspendDepth > 0 || _disposed) return;
    _dirtyGeneration++;
    if (_dirty) return; // exactly one preference write per session
    _dirty = true;
    unawaited(_prefs.setBool(prefsKeyDirty, true));
  }

  /// Uploads if the dirty flag is set and the content digest differs from the
  /// last accepted upload; an equal digest only clears the flag.
  ///
  /// A server without the feature (404) keeps the flag until a capable server
  /// appears. The in-flight guard must be set before the first await: `hidden`
  /// and `paused` arrive back to back and would upload twice.
  Future<void> flushIfDirty() async {
    if (!_dirty || _suspendDepth > 0 || _flushInFlight || _disposed) return;
    if (!_serverSupportsBackups()) return;
    if (_serverWithoutApi != null && _serverWithoutApi == _currentServer()) return;
    if (!_settings.autoBackupEnabled) return;

    _flushInFlight = true;
    final generation = _dirtyGeneration;
    ConfigBackupUploader? uploader;
    try {
      if ((await _readApiKey())?.isEmpty ?? true) return;
      // Without images: the server never receives them, and reading them would
      // waste the few seconds available after `paused`.
      final payload = await backupService.collect(
        kind: ConfigBackupKind.auto,
        includeImages: false,
      );
      final digest = payload.contentDigest;
      if (digest == _prefs.getString(prefsKeyLastUploadedDigest)) {
        appLog('AutoBackup: configuration unchanged since the last upload.');
        await _clearDirtyIfUnchanged(generation);
        return;
      }
      uploader = _uploaderFactory();
      await uploader.upload(payload);
      await _prefs.setString(prefsKeyLastUploadedDigest, digest);
      await _prefs.setString(
          prefsKeyLastUploadAt, DateTime.now().toUtc().toIso8601String());
      await _prefs.remove(prefsKeyLastFailure);
      await _clearDirtyIfUnchanged(generation);
      appLog('AutoBackup: snapshot uploaded.');
      _notify();
    } on OvmsApiException catch (e) {
      if (e.kind == OvmsApiErrorKind.notFound ||
          e.detail == ConfigBackupApiService.detailDisabled) {
        // No API or disabled by the operator: not a reportable failure, and
        // not asked again this session.
        _serverWithoutApi = _currentServer();
        appLog('AutoBackup: server has no backup API or has it disabled, keeping the dirty flag.');
      } else {
        await _recordFailure(_classify(e));
        appLog('AutoBackup: upload failed, will retry: $e');
      }
    } on ConfigBackupLimitException catch (e) {
      await _recordFailure(e.limit == ConfigBackupLimit.storageFull
          ? AutoBackupFailure.storageFull
          : AutoBackupFailure.other);
      appLog('AutoBackup: upload refused by a limit, will retry: $e');
    } catch (e) {
      await _recordFailure(AutoBackupFailure.other);
      appLog('AutoBackup: upload failed, will retry: $e');
    } finally {
      uploader?.dispose();
      _flushInFlight = false;
    }
  }

  String _currentServer() => _prefs.getString(_prefsKeyServer) ?? '';

  static AutoBackupFailure _classify(OvmsApiException e) => switch (e.statusCode) {
        422 => AutoBackupFailure.refused,
        413 => AutoBackupFailure.storageFull,
        _ => switch (e.kind) {
            OvmsApiErrorKind.network ||
            OvmsApiErrorKind.timeout =>
              AutoBackupFailure.unreachable,
            _ => AutoBackupFailure.other,
          },
      };

  Future<void> _recordFailure(AutoBackupFailure failure) async {
    await _prefs.setString(prefsKeyLastFailure, failure.name);
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Clears the flag unless a change arrived during the flush; that one is not
  /// uploaded yet.
  Future<void> _clearDirtyIfUnchanged(int generation) async {
    if (_dirtyGeneration != generation) return;
    _dirty = false;
    await _prefs.remove(prefsKeyDirty);
  }

  /// Runs [body] (a restore) without its writes counting as changes.
  ///
  /// The flag is cleared only on success: a rolled-back restore must keep a
  /// change the user made before it.
  Future<T> suspended<T>(Future<T> Function() body) async {
    _suspendDepth++;
    final wasDirty = _dirty;
    try {
      final result = await body();
      _dirty = false;
      await _prefs.remove(prefsKeyDirty);
      return result;
    } catch (_) {
      _dirty = wasDirty;
      rethrow;
    } finally {
      _suspendDepth--;
      _lastStructuralRevision = _provider.structuralRevision;
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_started) {
      _settings.removeListener(_onSettingsChanged);
      _provider.removeListener(_onProviderChanged);
    }
    super.dispose();
  }
}
