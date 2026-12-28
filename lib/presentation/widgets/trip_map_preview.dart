import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/karto_api_service.dart';
import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/services/cache_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// The server and API key (checked by Karto on `/maps/…`) for a trip's map
/// preview. Read once per screen, not per row.
class KartoImageAuth {
  const KartoImageAuth({
    required this.serverAddress,
    required this.apiKey,
    this.exemptHost,
  });

  final String serverAddress;
  final String apiKey;

  /// The host whose certificate is accepted unvalidated, by the user's setting
  /// for this server ([certificateExemptHost]). Null validates everything.
  final String? exemptHost;

  /// Null when server or key is missing; the previews then show a placeholder.
  /// Read as the REST clients do ([storedApiServer],
  /// [storedCertificateExemptHost]). Throws what the key's store throws.
  static Future<KartoImageAuth?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final apiKey = await SecureCredentialStore.readApiKey();
    final server = storedApiServer(prefs);
    if (apiKey == null || apiKey.isEmpty || server == null) return null;
    return KartoImageAuth(
      serverAddress: server,
      apiKey: apiKey,
      exemptHost: storedCertificateExemptHost(prefs),
    );
  }

  /// [load] for a screen: a key that cannot be read is logged and answered with
  /// null.
  static Future<KartoImageAuth?> tryLoad() async {
    try {
      return await load();
    } catch (e) {
      appLog('KartoImageAuth: the preview key could not be read: $e');
      return null;
    }
  }

  /// The address of the preview at [path], or null for an empty or climbing
  /// path. The request carries the API key, so the path is encoded
  /// ([encodeApiPath]): `?` and `#` stay in it, and `.` or `..` segments are
  /// refused, or the key could be sent to another endpoint.
  Uri? previewUri(String path) {
    final encoded = encodeApiPath(path);
    if (encoded == null || encoded.isEmpty) return null;
    final uri = Uri.tryParse(
        'https://$serverAddress/api/${KartoApiService.apiPathName}/$encoded');
    return uri == null || uri.host.isEmpty ? null : uri;
  }

  /// The previews' cache; under a certificate exemption one that accepts
  /// [exemptHost]'s certificate.
  BaseCacheManager get cacheManager => CacheService.previewCache(exemptHost);
}

/// A trip's route as rendered by the server (600 × 400), fetched with the API
/// key and cached. [path] is `TripSummary.previewPathFor`; an empty or
/// malformed one, or no [auth], draws the map icon.
class TripMapPreview extends StatelessWidget {
  const TripMapPreview({
    super.key,
    required this.path,
    required this.auth,
    this.iconSize = 40,
    this.decodeWidth,
  });

  final String path;
  final KartoImageAuth? auth;
  final double iconSize;

  /// Decode width in physical pixels; the height follows. Null keeps the
  /// server's size, which is wasteful for a thumbnail.
  final int? decodeWidth;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    final auth = this.auth;
    final uri = auth == null || path.isEmpty ? null : auth.previewUri(path);
    if (auth == null || uri == null) {
      return Icon(Icons.map_outlined,
          size: iconSize, color: palette.textTertiary);
    }
    return CachedNetworkImage(
      imageUrl: uri.toString(),
      httpHeaders: {'X-API-Key': auth.apiKey},
      cacheManager: auth.cacheManager,
      memCacheWidth: decodeWidth,
      fit: BoxFit.cover,
      placeholder: (context, url) =>
          const Center(child: CircularProgressIndicator()),
      errorWidget: (context, url, error) =>
          Icon(Icons.error_outline, size: iconSize, color: palette.warning),
    );
  }
}
