# OVMS Connect

See how your electric car is doing, from anywhere. OVMS Connect is an app for Android and iOS that works with
an OVMS module ([Open Vehicle Monitoring System](https://www.openvehicles.com/)) in your car: it shows state of
charge, range and position, sends commands such as preconditioning, and sets up the module for you.

## Get the app

<p>
  <a href="https://apps.apple.com/app/ovms-connect/id6747955064"><img align="middle" width="162" src="https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/black/en-us" alt="Download on the App Store"></a>
  <a href="https://play.google.com/store/apps/details?id=com.CrashOverride.OVMS"><img align="middle" width="207" src="https://play.google.com/intl/en_us/badges/static/images/badges/en_badge_web_generic.png" alt="Get it on Google Play"></a>
  <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/CrashOverride2/OVMS-Connect"><img align="middle" width="207" src="https://raw.githubusercontent.com/ImranR98/Obtainium/main/assets/graphics/badge_obtainium.png" alt="Get it on Obtainium"></a>
</p>

- **App Store and Google Play:** the app costs a small amount there. **Buying it supports the project:** the income
  helps pay for the Apple and Google developer accounts and for the extensive testing behind every version.
- **Obtainium** (Android) installs the free APK from this page and keeps it up to date.
- **APK by hand** (Android): download it from the
  [latest release](https://github.com/CrashOverride2/OVMS-Connect/releases/latest) and open it on the phone. Android
  asks once whether your browser may install apps.

**Try new versions early:** join the beta on [TestFlight](https://testflight.apple.com/join/umGZTpWq) (iOS) or
[Google Play](https://play.google.com/apps/testing/com.CrashOverride.OVMS) (Android).

<p>
  <img src="docs/images/overview.webp" width="200" alt="Overview with state of charge, range and command buttons">
  <img src="docs/images/vehicle.webp" width="200" alt="The car from above with the lock and temperatures">
  <img src="docs/images/map-charge-points.webp" width="200" alt="Map with the car and its charge points">
  <img src="docs/images/trip-details.webp" width="200" alt="A recorded trip with route and consumption">
</p>

<sub>Demo vehicle with made-up data. Map data © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors.</sub>

**New here?** Read [From the box to the app](docs/getting-started.md), then the
[user guide](docs/README.md).

## What you can do

| | |
| --- | --- |
| **See how the car is** | state of charge, range, charging progress, doors, tires and temperatures |
| **Control it** | climate, charging, locking and your own commands; a weekly plan for preconditioning |
| **Find it** | the car on the map, the way back to it, and the places where you charged |
| **Look back** | trips with their route, charges with their curve, and charts of single values |
| **Stay informed** | [notifications](#notifications) by push, ntfy or email, and home screen widgets |
| **Automate it** | Siri, shortcuts and automation apps |
| **Look after the module** | setup wizard, configuration, firmware updates, logs and a console |

The app manages several vehicles, and you can adapt its dashboard, colors and vehicle picture. It speaks English,
German, Spanish and French.

It shows only what your car reports. Every screen is described in the [user guide](docs/screens/README.md).

### Notifications

Your car can report, for example, a finished charge or an alarm, also while the app is closed. With a PyOVMS server
you choose how, and you can combine the ways:

| Way | Works on | Good to know |
| --- | --- | --- |
| Push through Firebase | Android and iOS | with Turboserv; nothing else to install |
| [UnifiedPush](https://unifiedpush.org) | Android | if the server supports it; a distributor app of your choice, such as ntfy, delivers the messages |
| [ntfy](https://ntfy.sh) | every device ntfy runs on | the server sends to your topic, on ntfy.sh or your own ntfy server |
| Email | everywhere | to one or more confirmed addresses |

With a plain MQTT broker, messages arrive only while the app is connected. How to set it up:
[Notifications](docs/screens/settings.md#notifications).

## What you need

- An OVMS module in the car
- A phone or tablet with Android 7.1 or iOS 17.0, or later
- One of these connections:

| Connection | To | Good to know |
| --- | --- | --- |
| [PyOVMS](https://github.com/CrashOverride2/PyOVMS) server | an account, for example on Turboserv, or your own server | everything, including trips, history and push notifications |
| MQTT broker | your own broker or another service | live values and commands; no history, and messages only while the app is connected |
| OVMS V2 server | the original OVMS server | only while the app is open; no history, push or climate scheduler |
| Direct connection | the module itself, over its WiFi or your home network | without a server or the internet, but only near the car |

The full comparison is under
[What works with which server](docs/screens/README.md#what-works-with-which-server).

## Documentation

- [User guide](docs/README.md): start here
- [All screens](docs/screens/README.md)
- [Shortcuts and automations](docs/shortcuts.md)
- [Backup and restore](docs/backup.md)
- [Release notes](assets/docs/release_notes_en.md)

**The server is open source as well:** [PyOVMS](https://github.com/CrashOverride2/PyOVMS) is the server the app
works best with, and [PyOVMS-Karto](https://github.com/CrashOverride2/PyOVMS-Karto) records the trips. You can run both
yourself.

---

## Building from source

This part is for developers. More under [Development](docs/technical/development.md) and
[Architecture](docs/technical/architecture.md).

You need:

- Flutter 3.50 or later (the CI builds with 3.50.4)
- for Android: JDK 17 and the Android SDK 37
- for iOS: macOS with Xcode; CocoaPods is not used

```bash
flutter pub get
flutter gen-l10n          # generates lib/l10n/app_localizations*.dart
flutter run
```

Before building for iOS from Xcode, also run `tool/patch_spm_deployment_target.sh`, see
[Development](docs/technical/development.md#platform-pitfalls).

### Files that are not under version control

| File | For | From |
| --- | --- | --- |
| `android/key.properties` | signing release builds: `storeFile`, `storePassword`, `keyAlias`, `keyPassword` | create it yourself |
| Keystore (`*.jks`, `*.keystore`) | the key `storeFile` points to | create it yourself |
| `android/local.properties` | paths to the Android SDK and Flutter | created by Flutter |
| `android/app/google-services.json`, `ios/GoogleService-Info.plist` | push messages through Firebase | your own Firebase project |
| `lib/l10n/app_localizations*.dart` | translations as Dart code | `flutter gen-l10n` |
| `ios/Flutter/Generated.xcconfig`, `ios/Flutter/ephemeral/` | Flutter settings for Xcode | created by Flutter |

A debug build works without `key.properties`. A release build stops without it; exceptions are described under
[Development](docs/technical/development.md#android-signing).

The two Firebase files are missing from the public repository. Without them the build fails: create your own Firebase
project for your app ID and copy the files to these places.

This repository receives the source of every release from a private development repository, which also holds the
tests. Report bugs and suggest changes here all the same; an accepted change comes back with the next release.

### Release builds

```bash
flutter build appbundle   # Play Store
flutter build apk
flutter build ios
```

### Project structure

| Path | Content |
| --- | --- |
| [lib/core](lib/core) | providers, services, API clients, models, themes, utilities |
| [lib/presentation](lib/presentation) | screens and widgets |
| [lib/l10n](lib/l10n) | translations (ARB) |
| [assets](assets) | vehicle images, vehicle layouts, fonts, guide, release notes |
| [android](android), [ios](ios) | native parts: widgets, shortcuts, push, joining a WiFi |
| [tool](tool) | generators and helper scripts |
| [docs](docs/README.md) | documentation |

## Contributors

- **Carsten Schmiemann**: the app and the PyOVMS server
- **Phillipp Stengel**: early styling of the app; core and V2 protocol of the PyOVMS server

## License

Copyright (C) 2025-2026 Carsten Schmiemann and contributors

OVMS Connect is licensed under the GNU General Public License, version 3 only (GPL-3.0-only, [LICENSE](LICENSE)), with
an additional permission under section 7 for distribution through the Apple App Store and comparable platforms
([LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md)).

The licenses of the bundled third-party components are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). The app shows
the full texts under *About OVMS Connect* → *Open-source licenses*.
