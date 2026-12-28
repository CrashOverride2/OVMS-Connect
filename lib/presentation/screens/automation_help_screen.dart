import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';

class AutomationHelpScreen extends StatelessWidget {
  const AutomationHelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.automationHelp_title),
      ),
      body: ListView(
        padding: withBottomSystemInset(context, const EdgeInsets.all(16.0)),
        children: [
          const SizedBox(height: 24),

          if (Platform.isIOS) ...[
            _buildPlatformSection(
              context: context,
              l10n: l10n,
              icon: Icons.phone_iphone,
              title: l10n.automationHelp_iosTitle,
              children: [
                Text(
                  l10n.automationHelp_iosDescription,
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 16),
                _buildSubHeader(l10n.automationHelp_iosSetup),
                _buildBulletPoint(l10n.automationHelp_iosSetupStep1),
                _buildBulletPoint(l10n.automationHelp_iosSetupStep2),
                _buildBulletPoint(l10n.automationHelp_iosSetupStep3),
                _buildBulletPoint(l10n.automationHelp_iosSetupStep4),
                const SizedBox(height: 16),
                _buildSubHeader(l10n.automationHelp_iosParameters),
                _buildParameterItem(l10n.automationHelp_iosVehicleId),
                _buildParameterItem(l10n.automationHelp_iosCommandName),
                _buildParameterItem(l10n.automationHelp_iosCommandString),
                _buildParameterItem(l10n.automationHelp_iosPin),
                const SizedBox(height: 16),
                _buildSubHeader(l10n.automationHelp_iosSiri),
                Text(
                  l10n.automationHelp_iosSiriDescription,
                  style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic),
                ),
                const SizedBox(height: 16),
                _buildInfoBox(
                  context,
                  title: l10n.automationHelp_iosShortcutsTitle,
                  message: l10n.automationHelp_iosShortcutsMessage,
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],

          if (Platform.isAndroid) ...[
            _buildPlatformSection(
              context: context,
              l10n: l10n,
              icon: Icons.android,
              title: l10n.automationHelp_androidTitle,
              children: [
                Text(
                  l10n.automationHelp_androidDescription,
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 16),
                _buildSubHeader(l10n.automationHelp_androidUrlFormat),
                _buildCopyableCode(
                  context,
                  l10n.automationHelp_androidUrlExample,
                ),
                const SizedBox(height: 16),
                _buildSubHeader(l10n.automationHelp_androidParameters),
                _buildParameterItem(l10n.automationHelp_androidVehicle),
                _buildParameterItem(l10n.automationHelp_androidCommand),
                _buildParameterItem(l10n.automationHelp_androidCommandName),
                _buildParameterItem(l10n.automationHelp_androidPin),
                _buildParameterItem(l10n.automationHelp_androidBackground),
                const SizedBox(height: 16),
                _buildInfoBox(
                  context,
                  title: l10n.automationHelp_androidHomeScreenTitle,
                  message: l10n.automationHelp_androidHomeScreenMessage,
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],

          _buildSectionHeader(l10n.automationHelp_examples),
          const SizedBox(height: 12),

          if (Platform.isIOS) ...[
            Text(
              l10n.automationHelp_iosExamplesDescription,
              style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: 12),
            _buildIosExampleCard(
              title: l10n.automationHelp_iosExampleStatus,
              description: l10n.automationHelp_iosExampleStatusDesc,
            ),
            _buildIosExampleCard(
              title: l10n.automationHelp_iosExampleWakeup,
              description: l10n.automationHelp_iosExampleWakeupDesc,
            ),
            _buildIosExampleCard(
              title: l10n.automationHelp_iosExampleLock,
              description: l10n.automationHelp_iosExampleLockDesc,
            ),
            _buildIosExampleCard(
              title: l10n.automationHelp_iosExampleCustom,
              description: l10n.automationHelp_iosExampleCustomDesc,
            ),
          ],

          if (Platform.isAndroid) ...[
            _buildExampleCard(
              context,
              title: l10n.automationHelp_exampleStatus,
              url: l10n.automationHelp_exampleStatusUrl,
            ),
            _buildExampleCard(
              context,
              title: l10n.automationHelp_exampleWakeup,
              url: l10n.automationHelp_exampleWakeupUrl,
            ),
            _buildExampleCard(
              context,
              title: l10n.automationHelp_exampleLock,
              url: l10n.automationHelp_exampleLockUrl,
            ),
            _buildExampleCard(
              context,
              title: l10n.automationHelp_exampleCustom,
              url: l10n.automationHelp_exampleCustomUrl,
            ),
          ],
          const SizedBox(height: 24),

          _buildSectionHeader(l10n.automationHelp_tips),
          const SizedBox(height: 8),
          _buildBulletPoint(l10n.automationHelp_tip1),
          _buildBulletPoint(l10n.automationHelp_tip2),
          const SizedBox(height: 24),

          _buildSectionHeader(l10n.automationHelp_requirements),
          const SizedBox(height: 8),
          if (Platform.isIOS) _buildBulletPoint(l10n.automationHelp_requirementiOS),
          if (Platform.isAndroid) _buildBulletPoint(l10n.automationHelp_requirementAndroid),
          _buildBulletPoint(l10n.automationHelp_requirementConnection),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildSubHeader(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildPlatformSection({
    required BuildContext context,
    required AppLocalizations l10n,
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    // Plain page text, not a card, like the privacy policy and About screens.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...children,
      ],
    );
  }

  Widget _buildBulletPoint(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Text(
        text,
        style: const TextStyle(fontSize: 14),
      ),
    );
  }

  Widget _buildParameterItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0, left: 8.0),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 14,
          fontFamily: 'RobotoMono',
        ),
      ),
    );
  }

  Widget _buildCopyableCode(BuildContext context, String code) {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: AppColors.shadow,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              code,
              style: const TextStyle(
                fontFamily: 'RobotoMono',
                fontSize: 12,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 20),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: code));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(AppLocalizations.of(context)!.common_copiedToClipboard),
                  duration: Duration(seconds: 1),
                ),
              );
            },
            tooltip: AppLocalizations.of(context)!.common_copy,
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBox(BuildContext context, {required String title, required String message}) {
    return Container(
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.accentPrimary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: AppColors.accentPrimary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.accentPrimary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accentPrimary,
                  ),
                  softWrap: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: const TextStyle(fontSize: 14, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildExampleCard(BuildContext context, {required String title, required String url}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: ListTile(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            url,
            style: const TextStyle(
              fontFamily: 'RobotoMono',
              fontSize: 11,
            ),
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: url));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppLocalizations.of(context)!.common_copiedNamed(title)),
                duration: const Duration(seconds: 1),
              ),
            );
          },
          tooltip: AppLocalizations.of(context)!.common_copy,
        ),
      ),
    );
  }

  Widget _buildIosExampleCard({required String title, required String description}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12.0),
      child: ListTile(
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            description,
            style: const TextStyle(fontSize: 13),
          ),
        ),
      ),
    );
  }
}
