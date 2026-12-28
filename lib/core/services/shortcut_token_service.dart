import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Signs the `ovmsconnect://execute` links of the app's own shortcuts.
///
/// That intent filter is BROWSABLE, so any app or web page can open such a
/// link, and a deep-linked command is confirmed first. A shortcut link carries
/// a signature (`sig`) instead and runs without the prompt: an HMAC-SHA256,
/// keyed by this per-install token, over the vehicle, the custom command's name
/// and the command text that will run ([signatureMessage]). If the custom
/// command's text changes, its shortcut asks again.
///
/// The token never leaves the app; a bare `token=` in a link authorizes
/// nothing (`ShortcutsManagerService.upgradeLegacyShortcuts` re-signs those).
/// A signature does not replace the PIN.
abstract final class ShortcutTokenService {
  /// The token's legacy SharedPreferences key; the secure store moves a copy
  /// found there in.
  static const String legacyPrefsKey = SecureCredentialStore.shortcutTokenKey;

  /// Name of the query parameter that carries the signature.
  static const String signatureParameter = 'sig';

  /// Name of the query parameter older shortcuts carried the bare token in.
  static const String legacyTokenParameter = 'token';

  static Future<String>? _token;

  /// This install's token, created on first use. One future for all callers:
  /// two concurrent creations would leave links signed with the lost token.
  static Future<String> token() =>
      // A failed read is not remembered: the next call tries again.
      _token ??= _loadOrCreate().catchError((Object e, StackTrace s) {
        _token = null;
        return Future<String>.error(e, s);
      });

  static Future<String> _loadOrCreate() async {
    // Also reads and migrates a copy left in SharedPreferences.
    final existing = await SecureCredentialStore.readShortcutToken();
    if (existing != null && existing.isNotEmpty) return existing;

    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    // Base64url: no padding, no characters needing escaping in a query value.
    final created = base64Url.encode(bytes).replaceAll('=', '');
    await SecureCredentialStore.writeShortcutToken(created);
    appLog('ShortcutTokenService: created shortcut token');
    return created;
  }

  /// Removes the token, so every shortcut signed with it asks again. For the
  /// factory reset, which does not clear the secure store wholesale.
  static Future<void> delete() async {
    _token = null;
    await SecureCredentialStore.writeShortcutToken('');
  }

  /// Forgets the memoised token, for tests that change the store under it.
  @visibleForTesting
  static void debugReset() => _token = null;

  /// What a signature covers: the vehicle, the custom command's name and the
  /// command text that runs (a custom command's current text, not what the link
  /// says). Fields are length-prefixed and absent ones marked, so no two
  /// different links share a message.
  @visibleForTesting
  static String signatureMessage({
    required String? vehicleId,
    required String? commandName,
    required String? command,
  }) {
    String field(String? value) =>
        value == null ? '-' : '${value.length}:$value';
    return 'ovmsconnect-shortcut-v1|${field(vehicleId)}|'
        '${field(commandName)}|${field(command)}';
  }

  /// The signature a shortcut link for this content carries.
  static Future<String> sign({
    required String? vehicleId,
    required String? commandName,
    required String? command,
  }) async {
    final key = utf8.encode(await token());
    final message = signatureMessage(
        vehicleId: vehicleId, commandName: commandName, command: command);
    final digest = Hmac(sha256, key).convert(utf8.encode(message));
    return base64Url.encode(digest.bytes).replaceAll('=', '');
  }

  /// Whether [signature] was made by [sign] for exactly this content.
  static Future<bool> verify(
    String? signature, {
    required String? vehicleId,
    required String? commandName,
    required String? command,
  }) async {
    if (signature == null || signature.isEmpty) return false;
    final expected = await sign(
        vehicleId: vehicleId, commandName: commandName, command: command);
    return _constantTimeEquals(signature, expected);
  }

  /// Whether [candidate] is this install's token. Only for re-signing old
  /// links; it authorizes nothing.
  static Future<bool> isLegacyToken(String? candidate) async {
    if (candidate == null || candidate.isEmpty) return false;
    return _constantTimeEquals(candidate, await token());
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
