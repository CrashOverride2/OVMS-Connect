# Development

## Setup

Requirements and files that are not under version control: [README](../../README.md#building-from-source).

```bash
flutter pub get
tool/patch_spm_deployment_target.sh   # iOS only
flutter gen-l10n
flutter run -d android                # or: -d ios
```

`lib/l10n/app_localizations*.dart` is not under version control and must be generated before the analysis.

## Commands

| Command | Purpose |
| --- | --- |
| `flutter analyze` | static analysis |
| `flutter gen-l10n` | generate translations |
| `flutter build apk`, `flutter build appbundle` | Android release |
| `flutter build ios` | iOS release |
| `dart run flutter_native_splash:create` | generate the splash screen |
| `dart run flutter_launcher_icons` | generate the app icons |

The sources of splash screen and icons are in [tool/branding](../../tool/branding); the results are checked
in.

## Translations

1. Add the key to all four files `lib/l10n/app_{de,en,es,fr}.arb`.
2. Run `flutter gen-l10n`.
3. Use it in the code through `AppLocalizations.of(context)`.

## Documentation

- The documentation is in English. Pages under [docs/screens](../screens/README.md) are written for users:
  they use the app's English labels and leave out metric names and source files.
- A changed screen means updating its section there. A new screen also gets a row in
  [Screens and their sources](screen-sources.md).
- [getting-started.md](../getting-started.md) repeats the app's guide
  (`assets/docs/getting_started_en.md`) with screenshots. Change both together.
- Screenshots are in [docs/images](../images), as WebP, 600 pixels wide, with the app in English and a demo
  vehicle. Maps use the Turboserv map (Protomaps), which the app sets up after signing in.
  **Never use a real vehicle**: position, VIN, account and network names would be published.

## Code rules

[analysis_options.yaml](../../analysis_options.yaml) adds `strict-casts`, `unawaited_futures`,
`cancel_subscriptions` and `close_sinks` to `flutter_lints`. A future that is deliberately not awaited is
written as `unawaited(...)`.

## Scripts in tool/

| Script | Purpose | Needs |
| --- | --- | --- |
| `generate_third_party_notices.py` | generates [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md); run after every change to `pubspec.lock` | Flutter |
| `patch_spm_deployment_target.sh` | corrects the minimum iOS version in the generated Swift package; `--check` only checks | |
| `generate_timezone_regions.py` | generates `lib/core/utils/timezone_regions.dart` from the system's time zone data | |
| `instance_material_symbols_font.py` | creates the shipped static version from the variable symbol font | fonttools |
| `generate_material_symbols_data.py` | generates `lib/core/utils/material_symbols_data.dart` from the font | fonttools |
| `convert_vehicle_images.py` | converts vehicle images from PNG to WebP; `--quality`, `--dry-run` | `cwebp` |
| `dedupe_vehicle_images.py` | merges identical vehicle images and generates `lib/core/models/vehicle_image_aliases.dart`; `--dry-run` | |
| `build_getting_started_pdf.py` | creates a PDF from the guide, optionally for one language only | WeasyPrint |

Do not change generated files by hand.

## Android signing

`android/key.properties`:

```properties
storeFile=/path/to/keystore.jks
storePassword=…
keyAlias=…
keyPassword=…
```

Without this file a release build fails. For a release build with a debug signature, which is not suitable
for the store:

```bash
OVMS_ALLOW_DEBUG_SIGNED_RELEASE=true flutter build apk
```

When calling Gradle directly, `-PallowDebugSignedRelease` works too. If the file is incomplete, the error
names the missing entry.

## Platform pitfalls

Read this before changing build files, plugin versions or the manifest:

| Platform | Pitfall |
| --- | --- |
| Android | `shared_preferences_android` must be at least 2.5.2, or the release build does not start |
| Android | `GeolocatorLocationService` must stay in the manifest, or location requests return nothing |
| Android | `unifiedpush_android` is pinned to a fixed version |
| iOS | plugins come as Swift packages. A plugin that only ships a podspec does not fit into the project |
| iOS | after `flutter pub get` in the terminal, run `tool/patch_spm_deployment_target.sh` before Xcode opens the project |
| iOS | the extensions take their version number from their own `.xcconfig` files |
| Both | Flutter's own deep link handling is switched off; the app processes links itself |
