/// The hosted services the app knows by name: display name, connection data
/// and the links a new user needs.
///
/// Every entry is TLS-only with a trusted certificate on port 8883, so the
/// server form shows no port or TLS controls for them.
library;

import 'package:ovms_connect/core/services/server_profile.dart';

class PredefinedService {
  const PredefinedService({
    required this.host,
    required this.name,
    required this.kind,
    this.registerUrl,
    this.privacyUrl,
    this.isOfficial = false,
  });

  final String host;
  final String name;
  final ServerKind kind;
  final String? registerUrl;
  final String? privacyUrl;

  /// Whether this is the OVMS project's own server.
  final bool isOfficial;
}

/// The service the welcome flow signs in against without asking.
const PredefinedService defaultService = PredefinedService(
  host: 'turboserv.0-c.de',
  name: 'Turboserv',
  kind: ServerKind.pyovms,
  registerUrl: 'https://turboserv.0-c.de/register',
  privacyUrl: 'https://turboserv.0-c.de/privacy',
);

const List<PredefinedService> predefinedServices = [
  defaultService,
  PredefinedService(
    host: 'turboserv-test.0-c.de',
    name: 'Turboserv Test',
    kind: ServerKind.pyovms,
    registerUrl: 'https://turboserv-test.0-c.de/register',
    privacyUrl: 'https://turboserv-test.0-c.de/privacy',
  ),
  PredefinedService(
    host: 'ovms.dexters-web.de',
    name: 'Dexters Web',
    kind: ServerKind.mqtt,
    registerUrl: 'https://dexters-web.de/?action=NewAccount',
    privacyUrl: 'https://dexters-web.de/ovms-server-text_61.en.htm',
  ),
  PredefinedService(
    host: 'api.openvehicles.com',
    name: 'OpenVehicles',
    kind: ServerKind.mqtt,
    registerUrl: 'https://api.openvehicles.com/user/register',
    privacyUrl: 'https://www.openvehicles.com/privacypolicy',
    isOfficial: true,
  ),
];

PredefinedService? predefinedServiceFor(String? host) {
  if (host == null) return null;
  for (final service in predefinedServices) {
    if (service.host == host) return service;
  }
  return null;
}
