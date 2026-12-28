import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/app_version_widget.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  /// The app's public source, which GPLv3 section 6 owes its users.
  static const _sourceUrl =
      'https://github.com/CrashOverride2/OVMS-Connect';

  Future<void> _launchUrl(String url) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      appLog('Could not launch $url');
    }
  }

  Widget _buildSectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24.0, bottom: 8.0),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColors.accentPrimary,
            ),
      ),
    );
  }

  Widget _buildParagraph(BuildContext context, List<TextSpan> textSpans) {
    return RichText(
      text: TextSpan(
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5),
        children: textSpans,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final linkStyle = TextStyle(
      color: theme.colorScheme.primary,
      decoration: TextDecoration.underline,
    );

    const openSourceLibs = [
      'Flutter',
      'Dart',
      'mqtt5',
      'sqflite',
      'provider',
      'shared_pref',
      'intl',
      'uuid',
      'cupertino_icns',
      'maplibre',
      'latlong2',
      'fl_chart',
      'native_splash',
      'launcher_icns',
      'fl_local_notifications',
      'geolocator',
      'http',
      'firebase',
      'app_links',
      'url_launcher',
      'image_picker',
      'cached_network_img',
      'package_info_plus',
      'passkeys',
      'html',
      'home_widget',
      'path_provider',
      'archive',
      'file_selector',
      'unifiedpush',
      'web_socket_channel',
      'wakelock_plus',
      'secure_storage',
      'share_plus',
      'pmtiles',
      'Open Street Maps',
      'Protomaps',
      'Android Studio',
      'Visual Studio Code',
      'Gemini 2.5 Pro',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.about_title, style: theme.appBarTheme.titleTextStyle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle(context, l10n.about_description_title),
              _buildParagraph(context, [
                TextSpan(text: l10n.about_description_text),
              ]),
              _buildSectionTitle(context, l10n.about_acknowledgements_title),
              _buildParagraph(context, [
                TextSpan(text: "${l10n.about_acknowledgements_text} "),
                TextSpan(
                  text: "Open Vehicles GitHub",
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()
                    ..onTap =
                        () => _launchUrl('https://github.com/openvehicles'),
                ),
                const TextSpan(text: ", "),
                TextSpan(
                  text: "GoingElectric Forum",
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl(
                        'https://www.goingelectric.de/forum/viewtopic.php?f=63&t=77978'),
                ),
                const TextSpan(text: ", "),
                TextSpan(
                  text: "Smart Emotion Forum",
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl(
                        'https://www.smart-emotion.de/forum/thread/4917-ovms-connect-alternative-app-auf-mqtt-basis-f%C3%BCr-ios-android'),
                ),
                const TextSpan(text: "."),
              ]),
              _buildSectionTitle(context, l10n.about_contributions_title),
              _buildParagraph(context, [
                TextSpan(text: "${l10n.about_contributions_text} "),
                TextSpan(
                  text: "OVMS Connect",
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl(_sourceUrl),
                ),
                const TextSpan(text: "."),
              ]),
              // Only with a PyOVMS server configured. `isPyovms` is live and describes
              // the configured server, so the direct WiFi link does not hide this.
              ValueListenableBuilder<bool>(
                valueListenable: ServerProfile.isPyovms,
                builder: (context, isPyovms, _) {
                  if (!isPyovms) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Not localized on purpose: a product name.
                      _buildSectionTitle(context, 'PyOVMS Server'),
                      _buildParagraph(context, [
                        TextSpan(text: "${l10n.about_pyovms_text}\n"),
                        TextSpan(
                          text: "PyOVMS",
                          style: linkStyle,
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => _launchUrl(
                                'https://github.com/CrashOverride2/PyOVMS'),
                        ),
                        const TextSpan(text: "\n"),
                        TextSpan(
                          text: "PyOVMS Karto",
                          style: linkStyle,
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => _launchUrl(
                                'https://github.com/CrashOverride2/PyOVMS-Karto'),
                        ),
                      ]),
                    ],
                  );
                },
              ),
              _buildSectionTitle(context, l10n.about_openSource_title),
              _buildParagraph(context, [
                TextSpan(text: l10n.about_openSource_text),
              ]),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8.0,
                runSpacing: 4.0,
                children: openSourceLibs
                    .map((lib) => Chip(
                          label: Text(lib),
                          labelStyle: theme.textTheme.bodySmall,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 8),
              // Required by the dependencies' licences (Apache-2.0 section 4(a), the
              // BSD/MIT notice clauses), whatever licence the app itself has.
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'OVMS Connect',
                    applicationLegalese:
                        '© 2025-2026 Carsten Schmiemann and contributors',
                  ),
                  icon: const Icon(Icons.gavel_outlined),
                  label: Text(l10n.about_license_thirdParty),
                ),
              ),
              // GPLv3 section 5(d) requires this notice.
              _buildSectionTitle(context, l10n.about_license_title),
              _buildParagraph(context, [
                TextSpan(text: l10n.about_license_text),
                const TextSpan(text: '\n\n'),
                TextSpan(text: l10n.about_license_exception),
                const TextSpan(text: '\n\n'),
                TextSpan(
                  text: l10n.about_license_sourceLink,
                  style: linkStyle,
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _launchUrl(_sourceUrl),
                ),
              ]),
              _buildSectionTitle(context, l10n.about_developer_title),
              _buildParagraph(context, [
                TextSpan(text: l10n.about_developer_text),
              ]),
              const SizedBox(height: 8),
              const AppVersionWidget(),
            ],
          ),
        ),
      ),
    );
  }
}
