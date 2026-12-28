# Architecture

An overview of how the app is built.

## Overview

```mermaid
flowchart LR
  subgraph Remote
    B[MQTT broker / PyOVMS]
    M[Module on the WiFi]
    V[OVMS V2 server]
    R[PyOVMS REST API]
  end
  B --> MS[MqttService]
  M --> DC[DirectConnectionService]
  V --> V2[OvmsV2Connection]
  MS --> PM[processMessage]
  DC --> PM
  V2 --> PM
  PM --> P[OvmsDataProvider.metrics]
  P --> UI[Screens]
  P --> C[(SQLite cache)]
  P --> W[Home screen widgets]
  R --> UI
```

## Directories

| Path | Content |
| --- | --- |
| [lib/main.dart](../../lib/main.dart) | start, provider tree, deep links |
| [lib/core/providers](../../lib/core/providers) | `OvmsDataProvider`, its mixins, `AppSettingsProvider`, `metric_watch.dart` |
| [lib/core/services](../../lib/core/services) | connections, module access, push, widgets, storage |
| [lib/core/services/v2](../../lib/core/services/v2) | OVMS V2 protocol |
| [lib/core/api](../../lib/core/api) | clients for the PyOVMS server's REST API |
| [lib/core/controllers](../../lib/core/controllers) | UI logic outside the providers (map, timeline) |
| [lib/core/models](../../lib/core/models) | data models |
| [lib/core/theme](../../lib/core/theme) | palettes and themes |
| [lib/presentation](../../lib/presentation) | screens and widgets |
| [lib/platform_channels](../../lib/platform_channels) | counterpart of the iOS App Intents |

## Start

`main()` builds a `MultiProvider` of `NotificationService`, `WidgetService`, `NetworkMonitorService`,
`AppSettingsProvider`, `MqttService`, `OvmsDataProvider` and `AutoBackupScheduler`. If a server is stored,
the home page with the five tabs opens, otherwise the welcome screen. If the settings cannot be read, an
error page appears instead of an empty app.

## Providers

The state is held in two `ChangeNotifier` classes:

- `AppSettingsProvider`: settings of the app (theme, units, language, behavior).
- `OvmsDataProvider`: connection, vehicles, metrics, commands, notifications.

`OvmsDataProvider` extends [`OvmsDataProviderBase`](../../lib/core/providers/ovms_data_provider_base.dart)
with seven mixins:

| Mixin | Responsibility |
| --- | --- |
| [`VehicleManagementMixin`](../../lib/core/providers/mixins/vehicle_management_mixin.dart) | vehicle list, selection, discovery, persistence |
| [`CommandManagementMixin`](../../lib/core/providers/mixins/command_management_mixin.dart) | own commands, button assignment |
| [`NotificationManagementMixin`](../../lib/core/providers/mixins/notification_management_mixin.dart) | notification history, app badge |
| [`MessageProcessingMixin`](../../lib/core/providers/mixins/message_processing_mixin.dart) | incoming messages, metrics, events |
| [`ConnectionLifecycleMixin`](../../lib/core/providers/mixins/connection_lifecycle_mixin.dart) | connecting, reconnecting, foreground and background |
| [`TopicGenerationMixin`](../../lib/core/providers/mixins/topic_generation_mixin.dart) | topics to publish and subscribe |
| [`ConfigManagementMixin`](../../lib/core/providers/mixins/config_management_mixin.dart) | configuration and its persistence |

## Metrics

`OvmsDataProvider.metrics` is a flat map. The key is the full topic:

```dart
{
  'ovms/{username}/{vehicleId}/metric/v/b/soc': 75.5,
  'ovms/{username}/{vehicleId}/metric/v/e/locked': true,
}
```

The prefix changes with the active vehicle. Screens therefore never access the map directly but read by the
relative name:

```dart
final soc = provider.getMetric<double>('v/b/soc');  // read once
final live = context.watchMetric('v/b/soc');        // rebuild on change
```

`getMetric<T>` returns `null` if the value is missing or has another type.

### Values

[`metric_payload_parser.dart`](../../lib/core/utils/metric_payload_parser.dart) converts the module's text:

| Payload | Value |
| --- | --- |
| `yes`, `open` | `true` |
| `no`, `close`, `closed` | `false` |
| integer, decimal number | `int`, `double` |
| known list metric | list, split at `;`, otherwise at `,` |
| anything else | text |

### Subscribing

The helpers in [`metric_watch.dart`](../../lib/core/providers/metric_watch.dart) limit which widgets a change
rebuilds:

| Helper | Rebuilds on a change of |
| --- | --- |
| `watchMetric`, `watchListMetric`, `watchListEntry` | the value of one metric |
| `watchMetrics` | any of several values |
| `watchMetricPresence` | whether the metrics exist |
| `watchVehicleChrome` | the active vehicle and its appearance |
| `watchFormattingSettings` | units and formats |
| `watchAllMetrics` | any metric; only for the metric search |

A screen separates presence (the frame) from value (a single row). An unchanged reading triggers nothing.
Changes are reported in batches of 100 ms.

## Connections

Two settings must be told apart:

| Setting | Values | Meaning |
| --- | --- | --- |
| `ServerProfile.kind` | `pyovms`, `mqtt`, `v2` | which server is configured |
| `OvmsDataProvider.connectionMode` | `cloud`, `direct`, `v2` | where the data comes from right now |

Every connection translates its data into the MQTT topic space and hands it to `processMessage`. Screens,
cache and widgets do not know which one is in use.

| Connection | Implementation | Prefix in `metrics` |
| --- | --- | --- |
| MQTT | [`MqttService`](../../lib/core/services/mqtt_service.dart), [`OvmsCommandChannel`](../../lib/core/services/ovms_command_channel.dart) | `ovms/{username}/{vehicleId}/` or an own topic path |
| Direct | [`DirectConnectionService`](../../lib/core/services/direct_connection_service.dart): websocket `/msg` for data, `POST /api/execute` for commands | as for MQTT; without an account `ovms/direct/{vehicleId}/` |
| V2 | [`OvmsV2Connection`](../../lib/core/services/v2/ovms_v2_connection.dart), TCP port 6867, 6870 with TLS | `ovms/v2/{vehicleId}/` |

Details: [MQTT protocol](mqtt-protocol.md), [OVMS V2 protocol](v2-protocol.md).

## Services

| Service | Purpose |
| --- | --- |
| [`OvmsModuleService`](../../lib/core/services/ovms_module_service.dart) | setting up the module over its WiFi |
| [`ModuleShell`](../../lib/core/services/module_shell.dart) | shell access for the module configuration |
| [`OvmsOtaService`](../../lib/core/services/ovms_ota_service.dart) | firmware updates |
| [`ConfigBackupService`](../../lib/core/services/config_backup_service.dart), [`AutoBackupScheduler`](../../lib/core/services/auto_backup_scheduler.dart) | [configuration backups](config-backup-format.md) |
| [`PyovmsApiService`](../../lib/core/services/pyovms_api_service.dart) | sign-in and API key at the PyOVMS server |
| [`CommandExecutionService`](../../lib/core/services/command_execution_service.dart) | commands from [shortcuts](../shortcuts.md) |
| [`PmTilesLoopbackServer`](../../lib/core/services/pmtiles_loopback_server.dart) | serves tiles from a PMTiles archive on `127.0.0.1` |

Trips, charges, history and routes come from the PyOVMS server through the clients in
[lib/core/api](../../lib/core/api).

## Storage

| Place | Content |
| --- | --- |
| `SharedPreferences` | settings, vehicle list without secrets, own commands, notification history, client ID |
| Secure storage (Keystore, Keychain) through [`SecureCredentialStore`](../../lib/core/services/secure_credential_store.dart) | API key, passwords for V2 server, module and module WiFi, key for signed shortcuts |
| SQLite `ovms_metrics_cache.db` | last metrics of each vehicle, valid for 24 hours; saved every 30 seconds while connected, on disconnecting and on moving to the background |
| File cache | map previews of the trips |
| Inbox for push messages ([`NotificationInbox`](../../lib/core/services/notification_inbox.dart)) | messages received in the background until the next import |
| Widget storage | display data and access of the home screen widgets; on iOS in the App Group `group.CrashOverride.OVMS` |

If the device refuses secure storage, the app falls back to `SharedPreferences`. *Reset App* empties all
stores.

## Push notifications

Push exists only with a PyOVMS server. After connecting, the app registers the device for each vehicle.

| Platform | Way |
| --- | --- |
| Android | UnifiedPush if the server supports it and a distributor is installed, otherwise Firebase Cloud Messaging |
| iOS | Firebase Cloud Messaging; the `NotificationServiceExtension` files messages for the history |

The same message may also arrive over MQTT; the history recognizes duplicates per vehicle.

## Home screen widgets

While the app runs, [`WidgetService`](../../lib/core/services/widget_service.dart) writes the data to the
widget storage. Without the app, the widgets fetch it from the PyOVMS server themselves; with a plain MQTT
broker or a V2 server they keep the app's last state.

| Platform | Variants | Own fetch |
| --- | --- | --- |
| Android | standard, bar (4×1), mini (1×1) | WorkManager, every 15 minutes, only with a placed widget and stored access |
| iOS | small, medium, large, and three shapes for the lock screen | WidgetKit, about every 15 minutes |

## Native parts

| Path | Content |
| --- | --- |
| [android/…/OVMS](../../android/app/src/main/kotlin/com/CrashOverride/OVMS) | `MainActivity` with the platform channels, widgets, UnifiedPush service |
| [ShortcutsHelper.kt](../../android/app/src/main/kotlin/com/example/ovms_app/ShortcutsHelper.kt) | home screen shortcuts |
| [ios/Runner](../../ios/Runner) | `AppDelegate`, `SceneDelegate`, App Intents |
| [ios/OVMSWidget](../../ios/OVMSWidget) | WidgetKit extension |
| [ios/NotificationServiceExtension](../../ios/NotificationServiceExtension) | processes push messages before they are shown |

The platform channels cover deep links, shortcuts, widget storage, network status, joining a WiFi, the app
badge and restarting.
