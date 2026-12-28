# Third-Party Notices

OVMS Connect is distributed under the GNU General Public License, version 3,
with the additional permission described in
[LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md). It bundles the third-party
components listed below. **None of them is copyleft**, so all of them are
one-way compatible with the GPLv3 outbound licence.

This file is generated from the resolved dependency graph — regenerate it with
`tool/generate_third_party_notices.py` after any change to `pubspec.lock`.

> Apache-2.0 section 4(a) and the BSD/MIT notice clauses require that the
> licence text reaches the user, not just this summary. The app satisfies that
> through the **Open-Source Licences** entry on the About screen, which renders
> Flutter's `LicensePage`: the build embeds every dependency's `LICENSE` file
> verbatim and the page displays them in full.

## Summary

| Licence | Packages |
| --- | ---: |
| BSD-3-Clause | 153 |
| MIT | 32 |
| Apache-2.0 | 20 |
| BSD-2-Clause | 7 |
| MPL-2.0 | 3 |
| BSD-3-Clause (+ bundled third-party) | 1 |
| MIT (+ bundled BSD-3-Clause) | 1 |
| **Total** | **217** |

### Compatibility notes

- **Apache-2.0** is one-way compatible with GPL **version 3** only — it is not
  compatible with GPLv2. This is one reason the project is GPL-3.0-only rather
  than GPL-2.0-or-later.
- **MPL-2.0** (`dbus`, `gtk`, `gsettings`, `geoclue`) is GPL-compatible through
  its own section 3.3. All four are Linux-desktop transitive dependencies and
  are not compiled into the Android or iOS builds.
- **BSD-2/3-Clause** and **MIT** impose only notice retention.

## Fonts

| Font | Licence | Copyright |
| --- | --- | --- |
| Material Symbols Rounded | Apache-2.0 | Copyright 2022 Google LLC |
| Roboto Mono | Apache-2.0 | Copyright 2015 Google Inc. |
| Droid Sans Mono | Apache-2.0 | Copyright 2008 The Android Open Source Project |

`assets/fonts/MaterialSymbolsRounded-Regular.ttf` is a static instance of
Google's variable original, produced by `tool/instance_material_symbols_font.py`.
Instancing is a modification under Apache-2.0 section 4(b); the tool that
performs it is in the repository and the derived file is noted here.

The commercially licensed **Comic Code** font that earlier releases bundled has
been removed. Do not reintroduce a font without an open licence.

## Map data and styles

| Component | Licence | Attribution |
| --- | --- | --- |
| Protomaps basemaps style (`assets/styles/protomaps-light.json`) | BSD-3-Clause | Copyright Protomaps LLC |
| Basemap vector tiles | ODbL 1.0 | © OpenStreetMap contributors |
| Sprites and glyphs (`protomaps.github.io`, fetched at runtime) | BSD-3-Clause | Copyright Protomaps LLC |
| OSM raster fallback tiles | ODbL 1.0 | © OpenStreetMap contributors |

The ODbL attribution is carried in the style's `sources.protomaps.attribution`
field and rendered by MapLibre. It must stay there.

## Native SDKs

These are linked at build time and are not part of this repository.

| SDK | Platform | Licence |
| --- | --- | --- |
| MapLibre Native (`org.maplibre.gl:android-sdk-opengl`, pod `MapLibre`) | Android, iOS | BSD-2-Clause |
| Firebase iOS SDK (`Firebase/Messaging`) | iOS | Apache-2.0 |
| Firebase Android SDK / Google Play services | Android | **Proprietary** — Google APIs Terms of Service |
| AndroidX (`work-runtime-ktx`, `glance-appwidget`) | Android | Apache-2.0 |
| `com.android.tools:desugar_jdk_libs` | Android | GPL-2.0-with-Classpath-Exception |

> **Google Play services is proprietary.** It is pulled in by
> `firebase_messaging` for push notifications. This is not a GPL violation for
> the app itself — the app is not a derivative work of it — but it does mean
> F-Droid will not build or distribute the default flavour. The `unifiedpush`
> dependency already present is the intended basis for a Play-services-free
> build flavour.

## Packages

`runtime` packages ship in the app; `dev/test` packages are build- and
test-time only and are not distributed.

| Package | Version | Licence | Scope | Copyright |
| --- | --- | --- | --- | --- |
| [_flutterfire_internals](https://firebase.google.com/docs/firestore) | 1.4.0 | BSD-3-Clause | runtime | Copyright 2017, the Chromium project authors |
| [ansicolor](https://github.com/google/ansicolor-dart) | 2.0.3 | Apache-2.0 | dev/test | — |
| [app_links](https://github.com/llfbandit/app_links) | 7.2.2 | Apache-2.0 | runtime | — |
| [app_links_linux](https://github.com/llfbandit/app_links/tree/main/app_links_linux) | 1.0.5 | Apache-2.0 | runtime | — |
| [app_links_platform_interface](https://github.com/llfbandit/app_links/tree/main/app_links_platform_interface) | 2.0.4 | Apache-2.0 | runtime | — |
| [app_links_web](https://github.com/llfbandit/app_links/tree/main/app_links_web) | 1.0.5 | Apache-2.0 | runtime | — |
| [archive](https://github.com/brendan-duncan/archive) | 4.7.1 | MIT | runtime | Copyright (c) 2013-2021 Brendan Duncan |
| [args](https://github.com/dart-lang/core/tree/main/pkgs/args) | 2.7.0 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [async](https://github.com/dart-lang/core/tree/main/pkgs/async) | 2.13.1 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [boolean_selector](https://github.com/dart-lang/tools/tree/main/pkgs/boolean_selector) | 2.1.2 | BSD-3-Clause | dev/test | Copyright 2016, the Dart project authors |
| [cached_network_image](https://github.com/Baseflow/flutter_cached_network_image) | 4.1.2 | MIT | runtime | Copyright (c) 2018 Rene Floor |
| [cached_network_image_platform_interface](https://github.com/Baseflow/flutter_cached_network_image) | 5.0.5 | MIT | runtime | Copyright (c) 2018 Rene Floor |
| [cached_network_image_web](https://github.com/Baseflow/flutter_cached_network_image) | 2.0.6 | MIT | runtime | Copyright (c) 2018 Rene Floor |
| [characters](https://github.com/dart-lang/core/tree/main/pkgs/characters) | 1.4.1 | BSD-3-Clause | runtime | Copyright 2019, the Dart project authors |
| [charcode](https://github.com/lrhn/charcode) | 1.4.0 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [checked_yaml](https://github.com/google/json_serializable.dart/tree/master/checked_yaml) | 2.0.4 | BSD-3-Clause | runtime | Copyright 2019, the Dart project authors |
| [cli_util](https://github.com/dart-lang/tools/tree/main/pkgs/cli_util) | 0.4.2 | BSD-3-Clause | dev/test | Copyright 2015, the Dart project authors |
| [clock](https://github.com/dart-lang/tools/tree/main/pkgs/clock) | 1.1.3 | Apache-2.0 | runtime | — |
| [code_assets](https://github.com/dart-lang/native/tree/main/pkgs/code_assets) | 2.2.0 | BSD-3-Clause | runtime | Copyright 2025, the Dart project authors |
| [collection](https://github.com/dart-lang/core/tree/main/pkgs/collection) | 1.19.1 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [convert](https://github.com/dart-lang/core/tree/main/pkgs/convert) | 3.1.2 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [cross_file](https://github.com/flutter/packages/tree/main/packages/cross_file) | 0.3.5+5 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [crypto](https://github.com/dart-lang/core/tree/main/pkgs/crypto) | 3.0.8 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [csslib](https://github.com/dart-lang/tools/tree/main/pkgs/csslib) | 1.0.2 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [cupertino_icons](https://github.com/flutter/packages/tree/main/third_party/packages/cupertino_icons) | 2.0.0 | MIT | runtime | Copyright (c) 2016 Vladimir Kharlampidi |
| [cupertino_ui](https://github.com/flutter/packages/tree/main/packages/cupertino_ui) | 1.1.8 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [dbus](https://github.com/canonical/dbus.dart) | 0.7.15 | MPL-2.0 | runtime | — |
| [device_info_plus](https://github.com/fluttercommunity/plus_plugins) | 13.3.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [device_info_plus_platform_interface](https://github.com/fluttercommunity/plus_plugins) | 8.1.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [equatable](https://github.com/felangel/equatable) | 3.0.0 | MIT | runtime | Copyright (c) 2026 Felix Angelov |
| [event_bus](https://github.com/marcojakob/dart-event-bus) | 2.0.1 | MIT | runtime | Copyright (c) 2013 Marco Jakob (majakob@gmx.ch) |
| [fake_async](https://github.com/dart-lang/test/tree/master/pkgs/fake_async) | 1.3.3 | Apache-2.0 | dev/test | — |
| [ffi](https://github.com/dart-lang/native/tree/main/pkgs/ffi) | 2.2.0 | BSD-3-Clause | runtime | Copyright 2019, the Dart project authors |
| [ffi_leak_tracker](https://github.com/halildurmus/win32/tree/main/packages/ffi_leak_tracker) | 0.1.2 | BSD-3-Clause | runtime | Copyright (c) 2026, Halil Durmus |
| [file](https://github.com/dart-lang/tools/tree/main/pkgs/file) | 7.0.1 | BSD-3-Clause | runtime | Copyright 2017, the Dart project authors |
| [file_selector](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector) | 1.1.0 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_android](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_android) | 0.5.2+13 | Apache-2.0 | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_ios](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_ios) | 0.5.3+7 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_linux](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_linux) | 0.9.4+1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_macos](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_macos) | 0.9.5+2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_platform_interface](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_platform_interface) | 2.7.0 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_web](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_web) | 0.9.5 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [file_selector_windows](https://github.com/flutter/packages/tree/main/packages/file_selector/file_selector_windows) | 0.9.3+6 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [firebase_core](https://firebase.google.com/docs/flutter/setup) | 5.3.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [firebase_core_platform_interface](https://github.com/firebase/flutterfire/tree/main/packages/firebase_core/firebase_core_platform_interface) | 8.2.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [firebase_core_web](https://github.com/firebase/flutterfire/tree/main/packages/firebase_core/firebase_core_web) | 4.3.0 | BSD-3-Clause | runtime | Copyright 2020 The Chromium Authors |
| [firebase_messaging](https://firebase.google.com/docs/cloud-messaging) | 17.2.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [firebase_messaging_platform_interface](https://github.com/firebase/flutterfire/tree/main/packages/firebase_messaging/firebase_messaging_platform_interface) | 4.12.1 | BSD-3-Clause | runtime | Copyright 2020, the Chromium project authors |
| [firebase_messaging_web](https://github.com/firebase/flutterfire/tree/main/packages/firebase_messaging/firebase_messaging_web) | 4.4.0 | BSD-3-Clause | runtime | Copyright 2020 The Chromium Authors |
| [fixnum](https://github.com/dart-lang/core/tree/main/pkgs/fixnum) | 1.1.1 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [fl_chart](https://flchart.dev/) | 1.3.2 | MIT | runtime | Copyright (c) 2022 Flutter 4 Fun |
| [flutter](https://flutter.dev) | 0.0.0 | BSD-3-Clause | runtime | Copyright 2014 The Flutter Authors |
| [flutter_cache_manager](https://github.com/Baseflow/flutter_cache_manager) | 3.6.0 | MIT | runtime | Copyright (c) 2017 Rene Floor |
| [flutter_driver](https://flutter.dev) | 0.0.0 | BSD-3-Clause | dev/test | Copyright 2014 The Flutter Authors |
| [flutter_launcher_icons](https://github.com/fluttercommunity/flutter_launcher_icons) | 0.14.4 | MIT | dev/test | Copyright (c) 2019 Mark O'Sullivan |
| [flutter_lints](https://github.com/flutter/packages/tree/main/packages/flutter_lints) | 6.0.0 | BSD-3-Clause | dev/test | Copyright 2013 The Flutter Authors |
| [flutter_local_notifications](https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications) | 23.2.0 | BSD-3-Clause | runtime | Copyright 2018 Michael Bui |
| [flutter_local_notifications_linux](https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications) | 9.0.0 | BSD-3-Clause | runtime | Copyright 2018 Michael Bui |
| [flutter_local_notifications_platform_interface](https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications_platform_interface) | 13.0.0 | BSD-3-Clause | runtime | Copyright 2020 Michael Bui |
| [flutter_local_notifications_web](https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications_web) | 2.1.1 | BSD-3-Clause | runtime | Copyright 2020 Michael Bui |
| [flutter_local_notifications_windows](https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications_windows) | 4.1.0 | BSD-3-Clause | runtime | Copyright 2024 Michael Bui |
| [flutter_localizations](https://github.com/flutter/flutter) | 0.0.0 | BSD-3-Clause | runtime | Copyright 2014 The Flutter Authors |
| [flutter_native_splash](https://github.com/jonbhanson/flutter_native_splash) | 2.4.8 | MIT | dev/test | Copyright (c) 2022 Jon Hanson |
| [flutter_plugin_android_lifecycle](https://github.com/flutter/packages/tree/main/packages/flutter_plugin_android_lifecycle) | 2.0.35 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [flutter_secure_storage](https://github.com/mogol/flutter_secure_storage/tree/develop/flutter_secure_storage) | 11.2.0 | BSD-3-Clause | runtime | Copyright 2017 German Saprykin |
| [flutter_secure_storage_darwin](https://github.com/juliansteenbakker/flutter_secure_storage) | 0.4.3 | BSD-3-Clause | runtime | Copyright 2025 Julian Steenbakker |
| [flutter_secure_storage_linux](https://github.com/mogol/flutter_secure_storage) | 3.0.3 | BSD-3-Clause | runtime | Copyright 2017 German Saprykin |
| [flutter_secure_storage_platform_interface](https://github.com/mogol/flutter_secure_storage) | 2.1.1 | BSD-3-Clause | runtime | Copyright 2017 German Saprykin |
| [flutter_secure_storage_web](https://github.com/mogol/flutter_secure_storage) | 2.1.1 | BSD-3-Clause | runtime | Copyright 2017 German Saprykin |
| [flutter_secure_storage_windows](https://github.com/mogol/flutter_secure_storage) | 4.2.2 | BSD-3-Clause | runtime | Copyright 2017 German Saprykin |
| [flutter_test](https://github.com/flutter/flutter) | 0.0.0 | BSD-3-Clause | dev/test | Copyright 2014 The Flutter Authors |
| [flutter_web_plugins](https://flutter.dev) | 0.0.0 | BSD-3-Clause | runtime | Copyright 2014 The Flutter Authors |
| [fuchsia_remote_debug_protocol](https://flutter.dev) | 0.0.0 | BSD-3-Clause | dev/test | Copyright 2014 The Flutter Authors |
| [geobase](https://github.com/navibyte/geospatial) | 1.5.0 | BSD-3-Clause | runtime | Copyright (c) 2020-2024 Navibyte |
| [geoclue](https://gitlab.freedesktop.org/geoclue/geoclue/-/wikis/home) | 0.1.1 | MPL-2.0 | runtime | — |
| [geolocator](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator) | 14.2.0 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_android](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator_android) | 5.3.1 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_apple](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator_apple) | 2.5.0 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_linux](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator_linux) | 0.3.0 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_platform_interface](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator_platform_interface) | 4.5.0 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_web](https://github.com/baseflow/flutter-geolocator/tree/main/geolocator_web) | 4.2.0 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [geolocator_windows](https://github.com/baseflow/flutter-geolocators) | 0.3.1 | MIT | runtime | Copyright (c) 2018 Baseflow |
| [glob](https://github.com/dart-lang/tools/tree/main/pkgs/glob) | 2.2.0 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [gsettings](https://github.com/canonical/gsettings.dart) | 0.2.8 | MPL-2.0 | runtime | — |
| [home_widget](https://github.com/ABausG/home_widget) | 0.11.0 | BSD-3-Clause | runtime | Copyright (c) 2020, Anton Borries |
| [hooks](https://github.com/dart-lang/native/tree/main/pkgs/hooks) | 2.2.0 | BSD-3-Clause | runtime | Copyright 2025, the Dart project authors |
| [html](https://github.com/dart-lang/tools/tree/main/pkgs/html) | 0.15.8 | MIT | runtime | Copyright (c) 2006-2013 James Graham and other contributors |
| [http](https://github.com/dart-lang/http/tree/master/pkgs/http) | 1.7.0 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [http_parser](https://github.com/dart-lang/http/tree/master/pkgs/http_parser) | 4.1.3 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [image](https://github.com/brendan-duncan/image) | 4.13.1 | MIT | dev/test | Copyright (c) 2013-2022 Brendan Duncan |
| [image_picker](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker) | 1.2.4 | Apache-2.0 | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_android](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_android) | 0.8.13+25 | Apache-2.0 | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_for_web](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_for_web) | 3.1.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_ios](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_ios) | 0.8.13+16 | Apache-2.0 | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_linux](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_linux) | 0.2.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_macos](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_macos) | 0.2.2+1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_platform_interface](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_platform_interface) | 2.11.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [image_picker_windows](https://github.com/flutter/packages/tree/main/packages/image_picker/image_picker_windows) | 0.2.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [integration_test](https://github.com/flutter/flutter) | 0.0.0 | BSD-3-Clause | dev/test | Copyright 2014 The Flutter Authors |
| [intl](https://github.com/dart-lang/i18n/tree/main/pkgs/intl) | 0.20.3 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [jni](https://github.com/dart-lang/native/tree/main/pkgs/jni) | 1.3.0 | BSD-3-Clause | runtime | Copyright 2022, the Dart project authors |
| [jni_flutter](https://github.com/dart-lang/native/tree/main/pkgs/jni_flutter) | 1.1.1 | BSD-3-Clause | runtime | Copyright 2026, the Dart project authors |
| [jni_util](https://github.com/dart-lang/native/tree/main/pkgs/jni_util) | 1.0.0 | BSD-3-Clause | runtime | Copyright 2026, the Dart project authors |
| [json_annotation](https://github.com/google/json_serializable.dart/tree/master/json_annotation) | 4.12.0 | BSD-3-Clause | runtime | Copyright 2017, the Dart project authors |
| [latlong2](https://github.com/ThexXTURBOXx/dart-latlong) | 0.10.1 | Apache-2.0 | runtime | — |
| [leak_tracker](https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker) | 11.0.2 | BSD-3-Clause | dev/test | Copyright 2022, the Dart project authors |
| [leak_tracker_flutter_testing](https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker_flutter_testing) | 3.0.10 | BSD-3-Clause | dev/test | Copyright 2022, the Dart project authors |
| [leak_tracker_testing](https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker_testing) | 3.0.2 | BSD-3-Clause | dev/test | Copyright 2022, the Dart project authors |
| [lints](https://github.com/dart-lang/core/tree/main/pkgs/lints) | 6.1.0 | BSD-3-Clause | dev/test | Copyright 2021, the Dart project authors |
| [listen](https://github.com/flutter/core-packages/tree/main/packages/listen) | 1.0.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [logging](https://github.com/dart-lang/core/tree/main/pkgs/logging) | 1.3.0 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [maplibre](https://github.com/josxha/flutter-maplibre) | 0.3.7+1 | BSD-3-Clause | runtime | Copyright 2024 Joscha Eckert (josxha) |
| [maplibre_android](https://github.com/josxha/flutter-maplibre) | 0.3.7+1 | BSD-3-Clause | runtime | Copyright 2024 Joscha Eckert (josxha); Copyright (c) 2021 MapLibre contributors |
| [maplibre_ios](https://github.com/josxha/flutter-maplibre) | 0.3.7+1 | BSD-3-Clause | runtime | Copyright 2024 Joscha Eckert (josxha); Copyright (c) 2021 MapLibre contributors |
| [maplibre_platform_interface](https://github.com/josxha/flutter-maplibre) | 0.3.7+1 | BSD-3-Clause | runtime | Copyright 2024 Joscha Eckert (josxha) |
| [maplibre_web](https://github.com/josxha/flutter-maplibre) | 0.3.7+1 | BSD-3-Clause | runtime | Copyright 2024 Joscha Eckert (josxha); Copyright (c) 2023, MapLibre contributors |
| [matcher](https://github.com/dart-lang/test/tree/master/pkgs/matcher) | 0.12.20 | BSD-3-Clause | dev/test | Copyright 2014, the Dart project authors |
| [material_color_utilities](https://github.com/material-foundation/material-color-utilities/tree/main/dart) | 0.13.0 | Apache-2.0 | runtime | — |
| [material_ui](https://github.com/flutter/packages/tree/main/packages/material_ui) | 1.14.0 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [meta](https://github.com/dart-lang/sdk/tree/main/pkg/meta) | 1.19.0 | BSD-3-Clause | runtime | Copyright 2016, the Dart project authors |
| [mgrs_dart](https://github.com/fegyi001/mgrs_dart) | 3.0.0 | MIT | runtime | Copyright (c) 2020 Gergely Padányi-Gulyás |
| [mime](https://github.com/dart-lang/tools/tree/main/pkgs/mime) | 2.1.0 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [mqtt5_client](https://github.com/shamblett/mqtt5_client) | 5.6.0 | MIT (+ bundled BSD-3-Clause) | runtime | Copyright (c) 2017 Steve Hamblett<steve.hamblett@linux.com>; Copyright 2016, the Dart project authors |
| [native_toolchain_c](https://github.com/dart-lang/native/tree/main/pkgs/native_toolchain_c) | 0.19.7 | BSD-3-Clause | runtime | Copyright 2023, the Dart project authors |
| [nested](https://github.com/rrousselGit/nested) | 1.0.0 | MIT | runtime | Copyright (c) 2019 Remi Rousselet |
| [objective_c](https://github.com/dart-lang/native/tree/main/pkgs/objective_c) | 9.6.4 | BSD-3-Clause | runtime | Copyright 2024, the Dart project authors |
| [octo_image](https://github.com/Baseflow/octo_image) | 2.3.0 | MIT | runtime | Copyright (c) 2020 Baseflow |
| [package_config](https://github.com/dart-lang/tools/tree/main/pkgs/package_config) | 3.0.0 | BSD-3-Clause | runtime | Copyright 2019, the Dart project authors |
| [package_info_plus](https://github.com/fluttercommunity/plus_plugins) | 10.2.2 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [package_info_plus_platform_interface](https://github.com/fluttercommunity/plus_plugins) | 4.1.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [passkeys](https://github.com/corbado/flutter-passkeys/tree/main/packages/passkeys/passkeys) | 2.24.2 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_android](https://docs.corbado.com/overview/welcome) | 2.15.0 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_darwin](https://docs.corbado.com/overview/welcome) | 0.4.8 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_doctor](https://github.com/corbado/flutter-passkeys/tree/main/packages/passkeys/passkeys_doctor) | 1.7.1 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_platform_interface](https://docs.corbado.com/overview/welcome) | 2.11.0 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_web](https://docs.corbado.com/overview/welcome) | 2.11.0 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [passkeys_windows](https://docs.corbado.com/overview/welcome) | 0.1.6 | BSD-3-Clause | runtime | Copyright (c) 2023, Corbado GmbH |
| [path](https://github.com/dart-lang/core/tree/main/pkgs/path) | 1.9.1 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [path_provider](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider) | 2.1.7 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [path_provider_android](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_android) | 2.3.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [path_provider_foundation](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_foundation) | 2.6.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [path_provider_linux](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_linux) | 2.2.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [path_provider_platform_interface](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_platform_interface) | 2.1.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [path_provider_windows](https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_windows) | 2.3.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [petitparser](https://petitparser.github.io) | 7.3.0 | MIT | runtime | Copyright (c) 2006-2026 Lukas Renggli |
| [platform](https://github.com/dart-lang/core/tree/main/pkgs/platform) | 3.2.0 | BSD-3-Clause | runtime | Copyright 2017, the Dart project authors |
| [plugin_platform_interface](https://github.com/flutter/packages/tree/main/packages/plugin_platform_interface) | 2.1.8 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [pmtiles](https://github.com/bramp/pmtiles-dart) | 2.2.0 | BSD-2-Clause | runtime | Copyright (c) 2023-2024, Andrew Brampton |
| [pointer_interceptor](https://github.com/flutter/packages/tree/main/packages/pointer_interceptor/pointer_interceptor) | 0.10.1+3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [pointer_interceptor_ios](https://github.com/flutter/packages/tree/main/packages/pointer_interceptor/pointer_interceptor_ios) | 0.10.1+1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [pointer_interceptor_platform_interface](https://github.com/flutter/packages/tree/main/packages/pointer_interceptor/pointer_interceptor_platform_interface) | 0.10.0+1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [pointer_interceptor_web](https://github.com/flutter/packages/tree/main/packages/pointer_interceptor/pointer_interceptor_web) | 0.10.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [pool](https://github.com/dart-lang/tools/tree/main/pkgs/pool) | 1.5.3 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [posix](https://github.com/onepub-dev/dart_posix) | 6.5.4 | MIT | runtime | Copyright (c) 2020 Brett Sutton |
| [process](https://github.com/dart-lang/tools/tree/main/pkgs/process) | 5.0.6 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [proj4dart](https://github.com/maRci002/proj4dart) | 3.0.1 | MIT | runtime | Copyright (c) 2020 maRci002, Gergely Padányi-Gulyás (fegyi001) |
| [protobuf](https://github.com/google/protobuf.dart/tree/master/protobuf) | 6.1.0 | BSD-3-Clause | runtime | Copyright 2013, the Dart project authors |
| [provider](https://github.com/rrousselGit/provider) | 6.1.6 | MIT | runtime | Copyright (c) 2019 Remi Rousselet |
| [pub_semver](https://github.com/dart-lang/tools/tree/main/pkgs/pub_semver) | 2.2.1 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [pubspec_parse](https://github.com/dart-lang/tools/tree/main/pkgs/pubspec_parse) | 1.7.0 | BSD-3-Clause | runtime | Copyright 2018, the Dart project authors |
| [record_use](https://github.com/dart-lang/native/tree/main/pkgs/record_use) | 1.1.1 | BSD-3-Clause | runtime | Copyright 2024, the Dart project authors |
| [rxdart](https://github.com/ReactiveX/rxdart) | 0.28.0 | Apache-2.0 | runtime | — |
| [share_plus](https://github.com/fluttercommunity/plus_plugins) | 13.3.1 | BSD-3-Clause | runtime | Copyright 2017, the Flutter project authors |
| [share_plus_platform_interface](https://github.com/fluttercommunity/plus_plugins) | 7.2.0 | BSD-3-Clause | runtime | Copyright 2017 The Chromium Authors |
| [shared_preferences](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences) | 2.5.6 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_android](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_android) | 2.5.5 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_foundation](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_foundation) | 2.6.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_linux](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_linux) | 2.4.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_platform_interface](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_platform_interface) | 2.4.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_web](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_web) | 2.4.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [shared_preferences_windows](https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_windows) | 2.4.1 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [simple_sparse_list](https://github.com/mezoni/simple_sparse_list) | 0.1.4 | BSD-3-Clause | runtime | Copyright (c) 2024, Andrew Mezoni |
| [sky_engine](https://github.com/flutter/flutter) | 0.0.0 | BSD-3-Clause (+ bundled third-party) | runtime | Copyright (c) 2017-2022 Advanced Micro Devices, Inc; Copyright © 2005-2014 Rich Felker, et al |
| [source_span](https://github.com/dart-lang/tools/tree/main/pkgs/source_span) | 1.10.2 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [sqflite](https://github.com/tekartik/sqflite/tree/master/sqflite) | 2.4.8 | BSD-2-Clause | runtime | Copyright (c) 2019, Alexandre Roux Tekartik |
| [sqflite_android](https://github.com/tekartik/sqflite/tree/master/sqflite_android) | 2.4.8 | BSD-2-Clause | runtime | Copyright (c) 2019, Alexandre Roux Tekartik |
| [sqflite_common](https://github.com/tekartik/sqflite/tree/master/sqflite_common) | 2.5.19 | BSD-2-Clause | runtime | Copyright (c) 2019, Alexandre Roux Tekartik |
| [sqflite_darwin](https://github.com/tekartik/sqflite/tree/master/sqflite_darwin) | 2.4.6 | BSD-2-Clause | runtime | Copyright (c) 2019, Alexandre Roux Tekartik |
| [sqflite_platform_interface](https://github.com/tekartik/sqflite/tree/master/sqflite_platform_interface) | 2.4.4+1 | BSD-2-Clause | runtime | Copyright (c) 2019, Alexandre Roux Tekartik |
| [stack_trace](https://github.com/dart-lang/tools/tree/main/pkgs/stack_trace) | 1.12.2 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [stream_channel](https://github.com/dart-lang/tools/tree/main/pkgs/stream_channel) | 2.1.4 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [string_scanner](https://github.com/dart-lang/tools/tree/main/pkgs/string_scanner) | 1.4.1 | BSD-3-Clause | runtime | Copyright 2014, the Dart project authors |
| [sync_http](https://github.com/google/sync_http.dart) | 0.3.2 | BSD-3-Clause | dev/test | Copyright 2017, the Dart project authors |
| [synchronized](https://github.com/tekartik/synchronized.dart/tree/master/synchronized) | 3.6.1+3 | MIT | runtime | Copyright (c) 2016, Alexandre Roux Tekartik |
| [term_glyph](https://github.com/dart-lang/tools/tree/main/pkgs/term_glyph) | 1.2.2 | BSD-3-Clause | runtime | Copyright 2017, the Dart project authors |
| [test_api](https://github.com/dart-lang/test/tree/master/pkgs/test_api) | 0.7.14 | BSD-3-Clause | dev/test | Copyright 2018, the Dart project authors |
| [timezone](https://github.com/dart-lang/labs/tree/main/pkgs/timezone) | 0.11.2 | BSD-2-Clause | runtime | Copyright (c) 2014, timezone project authors |
| [typed_data](https://github.com/dart-lang/core/tree/main/pkgs/typed_data) | 1.4.0 | BSD-3-Clause | runtime | Copyright 2015, the Dart project authors |
| [unicode](https://github.com/mezoni/unicode) | 1.1.9 | BSD-3-Clause | runtime | Copyright (c) 2014, Andrew Mezoni |
| [unifiedpush_android](https://unifiedpush.org/developers/flutter) | 3.5.1 | Apache-2.0 | runtime | — |
| [unifiedpush_platform_interface](https://unifiedpush.org/developers/flutter) | 4.1.0 | Apache-2.0 | runtime | — |
| [unifiedpush_storage_interface](https://unifiedpush.org/developers/flutter) | 1.0.0 | Apache-2.0 | runtime | — |
| [universal_html](https://github.com/dint-dev/universal_html) | 2.3.0 | Apache-2.0 | runtime | — |
| [universal_io](https://github.com/dart-io-packages/universal_io) | 2.3.1 | Apache-2.0 | runtime | — |
| [url_launcher](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher) | 6.3.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_android](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_android) | 6.3.35 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_ios](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_ios) | 6.4.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_linux](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_linux) | 3.2.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_macos](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_macos) | 3.2.6 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_platform_interface](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_platform_interface) | 2.3.2 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_web](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_web) | 2.4.3 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [url_launcher_windows](https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_windows) | 3.1.7 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [uuid](https://github.com/Daegalus/dart-uuid) | 4.7.0 | MIT | runtime | Copyright (c) 2021 Yulian Kuncheff |
| [vector_math](https://github.com/flutter/core-packages/tree/main/packages/vector_math) | 2.4.4 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [vm_service](https://github.com/dart-lang/sdk/tree/main/pkg/vm_service) | 15.4.0 | BSD-3-Clause | dev/test | Copyright 2015, the Dart project authors |
| [wakelock_plus](https://github.com/fluttercommunity/wakelock_plus/tree/main/wakelock_plus) | 1.8.0 | BSD-3-Clause | runtime | Copyright (c) 2020-2023, creativecreatorormaybenot |
| [wakelock_plus_platform_interface](https://github.com/fluttercommunity/wakelock_plus/tree/main/wakelock_plus_platform_interface) | 1.7.0 | BSD-3-Clause | runtime | Copyright (c) 2020-2023, creativecreatorormaybenot |
| [web](https://github.com/dart-lang/web) | 1.1.2 | BSD-3-Clause | runtime | Copyright 2023, the Dart project authors |
| [web_socket](https://github.com/dart-lang/http/tree/master/pkgs/web_socket) | 1.0.1 | BSD-3-Clause | runtime | Copyright 2024, the Dart project authors |
| [web_socket_channel](https://github.com/dart-lang/http/tree/master/pkgs/web_socket_channel) | 3.0.3 | BSD-3-Clause | runtime | Copyright 2016, the Dart project authors |
| [webdriver](https://github.com/google/webdriver.dart) | 3.2.0 | Apache-2.0 | dev/test | — |
| [win32](https://win32.pub) | 6.4.0 | BSD-3-Clause | runtime | Copyright (c) 2024, Halil Durmus |
| [win32_registry](https://github.com/halildurmus/win32/tree/main/packages/win32_registry) | 3.0.3 | BSD-3-Clause | runtime | Copyright (c) 2023, Halil Durmus |
| [wkt_parser](https://github.com/fegyi001/wkt-parser-dart) | 2.0.0 | MIT | runtime | Copyright (c) 2020 Gergely Padányi-Gulyás |
| [xdg_directories](https://github.com/flutter/packages/tree/main/packages/xdg_directories) | 1.1.0 | BSD-3-Clause | runtime | Copyright 2013 The Flutter Authors |
| [xml](https://github.com/renggli/dart-xml) | 7.2.0 | MIT | runtime | Copyright (c) 2006-2026 Lukas Renggli |
| [yaml](https://github.com/dart-lang/tools/tree/main/pkgs/yaml) | 3.1.4 | MIT | runtime | Copyright (c) 2014, the Dart project authors; Copyright (c) 2006, Kirill Simonov |
