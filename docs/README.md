# OVMS Connect documentation

Welcome! These pages explain what the app does and how to use it. You do not need any
technical knowledge for the first two sections.

<p>
  <img src="images/overview.webp" width="230" alt="Overview tab with the car, its state of charge and the command buttons">
  <img src="images/vehicle.webp" width="230" alt="Vehicle tab with the car from above">
  <img src="images/map-charge-points.webp" width="230" alt="Map tab with the vehicle and places where it was charged">
</p>

## Getting started

| I want to … | Read |
| --- | --- |
| set up a new OVMS module and connect the app | [From the box to the app](getting-started.md), step by step with pictures |
| connect to an account or to my own server | [Setup and account](screens/setup.md) |
| know what my type of server can do | [What works with which server](screens/README.md#what-works-with-which-server) |

## Using the app

| I want to … | Read |
| --- | --- |
| see the state of my car, send commands, read notifications | [Overview, vehicle and commands](screens/dashboard.md) |
| find my car, or the places where I charged | [Map](screens/map.md) |
| look at past trips and charges | [Trips, charging and history](screens/trips-and-charging.md) |
| check the battery, tires or climate, or plan preconditioning | [Vehicle details](screens/vehicle-details.md) |
| change the look, units, dashboard or vehicle picture | [Settings](screens/settings.md) |
| change the module itself: WiFi, SIM, firmware | [Module and server](screens/module.md) |
| back up my settings or move to a new phone | [Backup and restore](backup.md) |
| control the car from the home screen, Siri or Tasker | [Shortcuts and automations](shortcuts.md) |
| find a particular screen | [All screens](screens/README.md) |
| see what changed in a version | [Release notes](../assets/docs/release_notes_en.md) ([German](../assets/docs/release_notes_de.md), [Spanish](../assets/docs/release_notes_es.md), [French](../assets/docs/release_notes_fr.md)) |

The screenshots show a demo vehicle with made-up data. Which values and entries you see
depends on your car, your module's firmware and your server. Map data in the screenshots:
© [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors.

## Running your own server

| Topic | Read |
| --- | --- |
| Passkey sign-in on your own PyOVMS server | [Passkeys with your own PyOVMS server](webauthn-self-hosted.md) |
| How app and module talk over MQTT | [MQTT protocol](technical/mqtt-protocol.md) |
| The original OVMS server protocol | [OVMS V2 protocol](technical/v2-protocol.md) |

## For developers

| Topic | Read |
| --- | --- |
| How the app is built | [Architecture](technical/architecture.md) |
| Setup, translations, signing | [Development](technical/development.md) |
| Which source file draws which screen | [Screens and their sources](technical/screen-sources.md) |
| Backup document format and server API | [Configuration backup format](technical/config-backup-format.md) |
| Vehicle layout files, adding a model | [Vehicle layouts](../assets/vehicle_configs/Readme.md) |

## Legal

[LICENSE](../LICENSE), [LICENSE-EXCEPTION.md](../LICENSE-EXCEPTION.md) and
[THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).
