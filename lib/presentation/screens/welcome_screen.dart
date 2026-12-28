import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/predefined_services.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/account_login_screen.dart';
import 'package:ovms_connect/presentation/screens/getting_started_screen.dart';
import 'package:ovms_connect/presentation/screens/server_settings_screen.dart';
import 'package:ovms_connect/presentation/widgets/config_restore_dialogs.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The first screen of an app with nothing configured: three cards, ordered by
/// how often each is the right one. Protocols, brokers and ports appear only
/// behind the third.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  Future<void> _restoreFromFile(BuildContext context) async {
    final payload = await pickBackupFile(context);
    if (payload == null || !context.mounted) return;
    final report = await runRestoreFlow(
      context,
      payload: payload,
      trusted: false,
      reconnect: false,
      resetNavigator: false,
    );
    if (report == null || !context.mounted) return;
    // A backup never holds the connection, so a restore alone leaves vehicles
    // without a server. The form reads what those vehicles know and says what
    // is still needed.
    final prefs = await SharedPreferences.getInstance();
    if (!context.mounted) return;
    final server = prefs.getString('mqtt_server');
    if (server != null && server.isNotEmpty) {
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ServerSettingsScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final hasVehicles = context.select<OvmsDataProvider, bool>(
        (p) => p.savedVehicles.isNotEmpty);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: withBottomSystemInset(
              context, const EdgeInsets.fromLTRB(24, 48, 24, 24)),
          children: [
            // The launcher icon with its black ground, clipped and not tinted, so it
            // looks the same in both themes.
            const Center(
              child: ClipOval(
                child: Image(
                  image: AssetImage('assets/images/branding/app_logo.png'),
                  width: 88,
                  height: 88,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l10n.appTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.welcome_tagline,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 40),
            _WelcomeCard(
              icon: Icons.login_outlined,
              title: l10n.welcome_haveAccount,
              subtitle: l10n.welcome_haveAccountSub(defaultService.name),
              primary: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AccountLoginScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _WelcomeCard(
              icon: Icons.auto_awesome_outlined,
              title: l10n.welcome_newHere,
              subtitle: l10n.welcome_newHereSub,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NewUserScreen()),
              ),
            ),
            const SizedBox(height: 12),
            _WelcomeCard(
              icon: Icons.dns_outlined,
              title: l10n.welcome_otherServer,
              subtitle: l10n.welcome_otherServerSub,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ServerSettingsScreen()),
              ),
            ),
            const SizedBox(height: 32),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                if (!hasVehicles)
                  TextButton.icon(
                    icon: const Icon(Icons.settings_backup_restore_outlined,
                        size: 18),
                    label: Text(l10n.serverSettings_restoreFromFile),
                    onPressed: () => _restoreFromFile(context),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: Text(l10n.welcome_readGuide),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const GettingStartedScreen()),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.accentPrimary;
    return Material(
      color: primary
          ? accent.withValues(alpha: 0.12)
          : AppColors.surfaceElevated.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: primary
                  ? accent.withValues(alpha: 0.6)
                  : AppColors.textTertiary.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: 28, color: accent),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a person with an unconfigured module needs, in order.
///
/// The account is created in the browser, where the server confirms the email;
/// the login that follows is the ordinary one.
class NewUserScreen extends StatelessWidget {
  const NewUserScreen({super.key});

  Future<void> _launch(String url) async {
    if (!await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication)) {
      appLog('Could not launch $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final service = defaultService;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.welcome_newHere)),
      body: SafeArea(
        child: ListView(
          padding: withBottomSystemInset(context, const EdgeInsets.all(24)),
          children: [
            Text(
              l10n.newUser_intro,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            _NewUserStep(
              number: 1,
              icon: Icons.memory_outlined,
              title: l10n.newUser_step1Title,
              body: l10n.newUser_step1Body,
            ),
            _NewUserStep(
              number: 2,
              icon: Icons.person_add_alt_outlined,
              title: l10n.newUser_step2Title(service.name),
              body: l10n.newUser_step2Body,
              action: service.registerUrl == null
                  ? null
                  : OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(l10n.newUser_register),
                      onPressed: () => _launch(service.registerUrl!),
                    ),
            ),
            _NewUserStep(
              number: 3,
              icon: Icons.phonelink_setup_outlined,
              title: l10n.newUser_step3Title,
              body: l10n.newUser_step3Body,
              action: FilledButton.icon(
                icon: const Icon(Icons.login_outlined),
                label: Text(l10n.newUser_signIn),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const AccountLoginScreen()),
                ),
              ),
              last: true,
            ),
            const SizedBox(height: 24),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: Text(l10n.welcome_readGuide),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const GettingStartedScreen()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewUserStep extends StatelessWidget {
  const _NewUserStep({
    required this.number,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.last = false,
  });

  final int number;
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.accentPrimary;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Text('$number',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(color: accent, fontWeight: FontWeight.bold)),
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: AppColors.textTertiary.withValues(alpha: 0.25),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 20, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(title,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(body, style: theme.textTheme.bodyMedium),
                  if (action != null) ...[
                    const SizedBox(height: 12),
                    Align(alignment: Alignment.centerLeft, child: action),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
