import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:io' show Platform;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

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
      color: AppColors.info,
      decoration: TextDecoration.underline,
    );
    
    List<TextSpan> thirdPartyServiceTextSpans;
    if (Platform.isIOS) {
      thirdPartyServiceTextSpans = [
        TextSpan(text: l10n.privacy_thirdPartyBodyIos),
        TextSpan(
          text: l10n.privacy_linkGoogle,
          style: linkStyle,
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              _launchUrl('https://policies.google.com/privacy');
            },
        ),
        const TextSpan(text: "\n"),
        TextSpan(
          text: l10n.privacy_linkApple,
          style: linkStyle,
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              _launchUrl('https://www.apple.com/legal/privacy/en-ww/');
            },
        ),
      ];
    } else {
      thirdPartyServiceTextSpans = [
        TextSpan(text: l10n.privacy_thirdPartyBodyAndroid),
        TextSpan(
          text: l10n.privacy_linkGoogle,
          style: linkStyle,
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              _launchUrl('https://policies.google.com/privacy');
            },
        ),
      ];
    }


    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.privacy_title, style: theme.appBarTheme.titleTextStyle),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.privacy_lastUpdated,
                style: TextStyle(fontStyle: FontStyle.italic, color: AppColors.textTertiary),
              ),
              _buildSectionTitle(context, l10n.privacy_introTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_introBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_infoTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_infoBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_thirdPartyTitle),
              _buildParagraph(context, thirdPartyServiceTextSpans),
              _buildSectionTitle(context, l10n.privacy_permissionsTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_permissionsBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_securityTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_securityBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_backupTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_backupBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_changesTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_changesBody),
              ]),
              _buildSectionTitle(context, l10n.privacy_contactTitle),
              _buildParagraph(context, [
                TextSpan(text: l10n.privacy_contactBody),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
