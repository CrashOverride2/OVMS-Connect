# Configuration backup format

For developers: the backup document, its limits and the server API. How to use backups is described
under [Backup and restore](../backup.md).

| File | Purpose |
| --- | --- |
| [config_backup.dart](../../lib/core/models/config_backup.dart) | document format |
| [config_backup_keys.dart](../../lib/core/utils/config_backup_keys.dart) | list of saved and excluded settings |
| [config_backup_service.dart](../../lib/core/services/config_backup_service.dart) | collecting and restoring |
| [config_backup_zip.dart](../../lib/core/services/config_backup_zip.dart) | reading and writing the ZIP |
| [config_backup_api_service.dart](../../lib/core/api/config_backup_api_service.dart) | server API |
| [auto_backup_scheduler.dart](../../lib/core/services/auto_backup_scheduler.dart) | automatic backups |
| [config_restore_dialogs.dart](../../lib/presentation/widgets/config_restore_dialogs.dart) | restore flow |
| [backup_restore_screen.dart](../../lib/presentation/screens/backup_restore_screen.dart) | screen |

## Document

```json
{
  "schemaVersion": 1,
  "meta": {
    "createdAt": "2026-01-01T12:00:00.000Z",
    "appVersion": "…", "platform": "android",
    "deviceName": "…", "deviceId": "…",
    "kind": "manual", "label": "…"
  },
  "settings": { "…": "…" },
  "vehicles": [ { "id": "{vehicleId}", "…": "…" } ],
  "activeVehicleId": "{vehicleId}",
  "commands": { "custom": [], "predefinedCustomizations": {} }
}
```

- `deviceId` is a shortened hash of the app's client ID. It only serves to group backups of the same
  device.
- `imagesOmitted` is present if own images were left out, `settingsOmitted` if settings were left out.
- `schemaVersion` and the sections `meta`, `settings`, `vehicles` and `commands` are mandatory.
  Everything else is read tolerantly: unknown and invalid entries are skipped and named in the report.
- A document with a higher `schemaVersion` is refused.

## Content

### Included

| Area | Scope |
| --- | --- |
| Display | designs and mode, own design colors, language, font, units |
| Map | provider, styles, label size, visible buttons, automatic zoom, charge point limit |
| Dashboard | battery card, fields for charging, driving and generating, own metric styles, layout style of the metrics |
| Behavior | refresh method, delay after commands, keep screen on, push on/off, timeline sources, history series, console favorites |
| Vehicle | ID, name, model, color, layout, status card, dashboard fields, map icon, own topic path, module addresses, own V2 server, button assignment |
| Commands | own commands and changes to the predefined ones |
| Images | own vehicle images, ZIP only |

The list `configBackupSettingKeys` is authoritative; a setting missing there is not backed up.

### Not included

| What | Why |
| --- | --- |
| Account and server passwords, API key, widget key, shortcut key | credentials |
| Module password, name and password of the module's WiFi, V2 password | credentials |
| Server address, port, user name, TLS settings, server type | the connection belongs to the device |
| Client ID, push registration | belongs to the installation |
| Notification and console history | not configuration |
| Hints seen, developer mode, widget data, state of the automatic backups | state of this device |

Two special cases:

- **Own commands are saved verbatim**, so a PIN in the command text is in the backup. The screen points
  this out.
- **A map tile URL with an access key is left out** and noted in `settingsOmitted`.

## File

*Export to file* creates `ovms-connect-backup-YYYYMMDD-HHMMSS.zip` with `backup.json` and the images
under `images/`. *Import from file* takes the ZIP or a single `backup.json`. Checked before unpacking:

| Limit | Value |
| --- | --- |
| Document | 2 MiB |
| Image | 8 MiB, 25 megapixels, 8192 pixels per edge |
| All images | 32 MiB |
| Total unpacked size | 40 MiB |
| Entries | 64 |

Entries other than `backup.json` and `images/<name>`, symbolic links and encrypted archives are refused.
On export the largest images are left out if the total limit would be exceeded.

## Server

The sections *Automatic Backups* and *Server Backups* appear only with a PyOVMS server. The document is
always uploaded without images.

### API

Base: `/api/v1/config-backups`

| Call | Effect |
| --- | --- |
| `GET /` | list without contents, plus `enabled` |
| `GET /quota` | usage and limits, optionally for one `device_id` |
| `GET /{id}` | document, unchanged |
| `POST /` | create; fields `kind`, `label`, `device_id`, `device_name`, `payload` (JSON as text) |
| `PATCH /{id}` | `{"kind": "manual"}` |
| `DELETE /{id}` | delete, even if the feature is switched off |

| Response | Meaning |
| --- | --- |
| 201 | created |
| 200 on `POST` | content unchanged, or merged with the last automatic backup |
| 403 `config_backups_disabled` | feature switched off on the server |
| 404 | not found, or the server does not know the feature |
| 409 | maximum number of manual backups reached |
| 413 | account storage full |
| 422 | content refused or document too large |

The server checks the document itself and refuses key names that look like credentials, embedded images
and nesting deeper than 32 levels. The app applies the same name check before uploading.

Server defaults:

| Setting | Value |
| --- | --- |
| Automatic backups per device | 10, the oldest is displaced |
| Manual backups per account | 10 |
| Devices per account | 20 |
| Document | 262,144 characters |
| Storage per account | 8,388,608 characters |
| Merge automatic backups | within 360 minutes |
| Minimum interval of automatic backups | 60 seconds |

### Automatic backups

1. A change to settings, vehicles or commands sets a flag that survives a restart.
2. When the app goes to the background, it collects the configuration and compares its checksum
   (without `meta`) with the last one uploaded. It uploads only if they differ.
3. If that fails, the flag stays. The next attempt follows at the next start or move to the background.

If the server does not support backups, this is remembered until the next app start and not reported as
an error.

## Restoring

- Vehicles are merged by ID, ignoring case. Credentials of existing vehicles are kept.
- Own commands are replaced, not merged.
- If an image is missing from the backup, the one on the device stays.
- The app's server setting does not change. If the active vehicle changes, the app reconnects.
- If applying fails, the previous values are written back.

### Trusted and foreign backups

A backup from the user's own server is trusted, a file is not. From a file the app does not take over:

| Area | Fields |
| --- | --- |
| Existing vehicles | module addresses, own V2 server, own topic path |
| Settings | unattended shortcut links, own map tile URL |

The reason: the app sends stored passwords to these addresses. If a backup from the server changes such
addresses, the confirmation lists every change with its old and new value.

