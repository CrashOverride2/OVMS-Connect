import 'package:flutter/services.dart' show rootBundle;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/utils/app_log.dart';

/// The version whose release notes this install has been shown, so the what's-new
/// dialog appears once per version. Excluded from the backup.
const String prefsKeyWhatsNewSeenVersion = 'whats_new_seen_version';

/// One version's block of the release notes: everything under its `## x.y.z`
/// heading.
class ReleaseNote {
  const ReleaseNote({required this.version, required this.body});

  final String version;

  /// The Markdown without the heading; the dialog shows the version in its title.
  final String body;
}

/// The release notes shipped with the app, and the once-per-version rule.
///
/// One document per locale, `assets/docs/release_notes_<locale>.md` (not the ARB
/// files), with every version as a `## x.y.z` section, newest first.
/// `test/release_notes_test.dart` refuses a `pubspec.yaml` version without a
/// section in every locale.
class ReleaseNotes {
  ReleaseNotes._();

  static const Set<String> _availableLocales = {'de', 'en', 'es', 'fr'};

  /// The running version, `x.y.z` without the build number; null when the platform
  /// does not answer. Overridable for tests.
  static Future<String?> Function() currentVersion = _platformVersion;

  static Future<String?> _platformVersion() async {
    try {
      return (await PackageInfo.fromPlatform()).version;
    } catch (e) {
      appLog('ReleaseNotes: could not read the app version: $e');
      return null;
    }
  }

  /// The document for [languageCode], else the English one, else an empty string.
  static Future<String> load(String languageCode) async {
    final locale =
        _availableLocales.contains(languageCode) ? languageCode : 'en';
    try {
      return await rootBundle.loadString('assets/docs/release_notes_$locale.md');
    } catch (e) {
      appLog('ReleaseNotes: could not load notes for $locale: $e');
      return '';
    }
  }

  /// Splits a document into its versions, in document order. Only `## ` headings
  /// delimit a version, `###` belongs to the body; text before the first heading is
  /// dropped.
  static List<ReleaseNote> parse(String source) {
    final notes = <ReleaseNote>[];
    String? version;
    final body = StringBuffer();

    void flush() {
      final current = version;
      if (current == null) return;
      notes.add(ReleaseNote(version: current, body: body.toString().trim()));
      body.clear();
    }

    for (final line in source.split('\n')) {
      final heading = RegExp(r'^##\s+(\S+)\s*$').firstMatch(line.trim());
      if (heading != null) {
        flush();
        version = heading.group(1);
        continue;
      }
      if (version != null) body.writeln(line);
    }
    flush();
    return notes;
  }

  /// The notes for [version], or null when the document has none.
  static ReleaseNote? sectionFor(String source, String version) {
    for (final note in parse(source)) {
      if (note.version == version) return note;
    }
    return null;
  }

  static bool wasSeen(SharedPreferences prefs, String version) =>
      prefs.getString(prefsKeyWhatsNewSeenVersion) == version;

  static Future<void> markSeen(SharedPreferences prefs, String version) =>
      prefs.setString(prefsKeyWhatsNewSeenVersion, version);
}
