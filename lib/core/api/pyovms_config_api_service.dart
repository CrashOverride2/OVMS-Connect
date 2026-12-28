import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/pyovms_config_models.dart';

/// The PyOVMS server's per-vehicle configuration, as the web UI exposes it.
///
/// Every path is `/api/v1`, which a plain MQTT broker does not serve: check
/// `ServerProfile.isPyovms` first. Failures are [OvmsApiException]s; see
/// [OvmsApiClient].
class PyovmsConfigApiService extends OvmsApiClient {
  PyovmsConfigApiService({super.client, Duration? timeout})
      : super(
          apiPath: 'v1',
          timeout: timeout ?? const Duration(seconds: 20),
        );

  /// Every vehicle of the API key's owner, with the numeric row id that
  /// [updateVehicle] needs.
  Future<List<PyovmsVehicleConfig>> fetchVehicles() {
    return getJson(
      'vehicles',
      parse: (json) => [
        for (final entry in (json as List))
          PyovmsVehicleConfig.fromJson(entry as Map<String, dynamic>),
      ],
    );
  }

  /// The server-side record for one module id, or null when the server does not
  /// have that vehicle.
  Future<PyovmsVehicleConfig?> fetchVehicle(String vehicleId) async {
    final wanted = vehicleId.toUpperCase();
    final vehicles = await fetchVehicles();
    for (final vehicle in vehicles) {
      if (vehicle.vehicleId.toUpperCase() == wanted) return vehicle;
    }
    return null;
  }

  /// Applies [changes] to the vehicle with server row id [dbId].
  ///
  /// The server writes exactly the keys that are present, so [changes] must
  /// carry only what the user changed; a full object would overwrite fields the
  /// screen never showed, such as the ntfy credentials.
  Future<PyovmsVehicleConfig> updateVehicle(
    int dbId,
    Map<String, dynamic> changes,
  ) {
    return putJson(
      'vehicles/$dbId',
      body: changes,
      parse: (json) =>
          PyovmsVehicleConfig.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Which kinds of history record this vehicle has uploaded, without crash and
  /// debug records (see [fetchLogs]).
  Future<List<DataLogType>> fetchDataLogTypes(String vehicleId) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/datalogs',
      parse: (json) => [
        for (final entry
            in ((json as Map<String, dynamic>)['types'] as List? ?? const []))
          DataLogType.fromJson(entry as Map<String, dynamic>),
      ],
    );
  }

  /// One page of the records of [recordType], newest first. The server refuses
  /// a [pageSize] above 200.
  Future<DataLogPage> fetchDataLogRecords({
    required String vehicleId,
    required String recordType,
    int page = 1,
    int pageSize = 50,
  }) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/datalogs/records',
      query: {
        'type': recordType,
        'page': '$page',
        'page_size': '$pageSize',
      },
      parse: (json) => DataLogPage.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Crash reports and debug records stored for this vehicle.
  Future<VehicleLogs> fetchLogs(String vehicleId, {int limit = 50}) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/logs',
      query: {'limit': '$limit'},
      parse: (json) => VehicleLogs.fromJson(json as Map<String, dynamic>),
    );
  }

  /// The vehicle's notification targets.
  Future<List<PushSubscriptionInfo>> fetchPushSubscriptions(String vehicleId) {
    return getJson(
      'vehicles/${apiSegment(vehicleId)}/push/subscriptions',
      parse: (json) => [
        for (final entry in ((json as Map<String, dynamic>)['subscriptions']
                as List? ??
            const []))
          PushSubscriptionInfo.fromJson(entry as Map<String, dynamic>),
      ],
    );
  }

  /// Adds an e-mail address to the vehicle's notification targets; one already
  /// there is updated, not duplicated.
  ///
  /// The address stays unconfirmed ([PushSubscriptionInfo.confirmed]) until the
  /// mailed link is used; adding it again resends the link. 422 means the
  /// address was refused, 429 too many resends.
  Future<PushSubscriptionInfo> addEmailRecipient(
    String vehicleId,
    String email,
  ) {
    return postJson(
      'vehicles/${apiSegment(vehicleId)}/push/email',
      body: {'email': email},
      expectedStatus: const {200, 201},
      parse: (json) =>
          PushSubscriptionInfo.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Adds an ntfy topic to the vehicle's notification targets; one already there
  /// gets the new server and credentials.
  ///
  /// [authMethod] is `bearer`, `basic` or `query`, or null for none. The server
  /// stores the credentials encrypted and never returns them.
  Future<PushSubscriptionInfo> addNtfyRecipient(
    String vehicleId, {
    required String topic,
    String? serverUrl,
    String? authMethod,
    String? authToken,
    String? authUser,
    String? authPassword,
    String? authQueryParamName,
  }) {
    return postJson(
      'vehicles/${apiSegment(vehicleId)}/push/ntfy',
      body: {
        'topic': topic,
        if (serverUrl != null && serverUrl.isNotEmpty) 'server_url': serverUrl,
        if (authMethod != null) 'auth_method': authMethod,
        if (authToken != null && authToken.isNotEmpty) 'auth_token': authToken,
        if (authUser != null && authUser.isNotEmpty) 'auth_user': authUser,
        if (authPassword != null && authPassword.isNotEmpty)
          'auth_password': authPassword,
        if (authQueryParamName != null && authQueryParamName.isNotEmpty)
          'auth_query_param_name': authQueryParamName,
      },
      expectedStatus: const {200, 201},
      parse: (json) =>
          PushSubscriptionInfo.fromJson(json as Map<String, dynamic>),
    );
  }

  /// Removes one notification target. A subscription of another vehicle than
  /// [vehicleId] answers 404.
  Future<void> deletePushSubscription(String vehicleId, int subscriptionId) =>
      delete('vehicles/${apiSegment(vehicleId)}/push/subscriptions/$subscriptionId');
}
