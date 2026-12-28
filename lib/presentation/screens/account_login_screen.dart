import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/predefined_services.dart';
import 'package:ovms_connect/core/services/pyovms_account_setup.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/getting_started_screen.dart';
import 'package:ovms_connect/presentation/widgets/account_setup_flow.dart';

/// Username/password sign-in, fixed to [defaultService].
///
/// Shares its login with the server form through [PyovmsAccountSetup], so the
/// two cannot drift.
class AccountLoginScreen extends StatefulWidget {
  const AccountLoginScreen({super.key});

  @override
  State<AccountLoginScreen> createState() => _AccountLoginScreenState();
}

class _AccountLoginScreenState extends State<AccountLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _busy = false;
  String _status = '';

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _launch(String url) async {
    if (!await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication)) {
      appLog('Could not launch $url');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: AppColors.danger,
      duration: const Duration(seconds: 5),
    ));
  }

  Future<void> _login({required bool passkey}) async {
    final l10n = AppLocalizations.of(context)!;
    if (!passkey && !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final provider = context.read<OvmsDataProvider>();
    final settings = context.read<AppSettingsProvider>();
    final setup = PyovmsAccountSetup(host: defaultService.host);
    final deviceKeyName =
        '${Platform.isIOS ? "ios" : "android"}-${provider.persistentClientId}';

    setState(() {
      _busy = true;
      _status = passkey
          ? l10n.serverSettings_passwordlessPrompt
          : l10n.serverSettings_status_loggingIn;
    });
    void onStatus(AccountSetupPhase phase) {
      if (mounted) setState(() => _status = accountSetupPhaseLabel(l10n, phase));
    }

    try {
      final result = passkey
          ? await setup.loginWithPasskey(
              deviceKeyName: deviceKeyName,
              promptTotp: () => showTotpDialog(context),
              onStatus: onStatus,
              settings: settings,
            )
          : await setup.loginWithPassword(
              username: _usernameController.text.trim(),
              password: _passwordController.text,
              deviceKeyName: deviceKeyName,
              promptTotp: () => showTotpDialog(context),
              onStatus: onStatus,
              settings: settings,
            );
      if (!mounted) return;

      switch (result) {
        case AccountSetupCancelled():
          return;
        case AccountSetupFailed():
          _showError(accountSetupFailureMessage(l10n, result));
          return;
        case AccountSetupSuccess():
          if (!passkey) TextInput.finishAutofillContext();
          await continueAfterAccountLogin(
            context,
            result: result,
            connectMqtt: !passkey,
            onStatus: (status) {
              if (mounted) setState(() => _status = status);
            },
          );
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final service = defaultService;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.accountLogin_title),
        actions: [
          IconButton(
            tooltip: l10n.gettingStarted_title,
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const GettingStartedScreen(
                    initialSection: GettingStartedScreen.loginSection),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: withBottomSystemInset(context, const EdgeInsets.all(24)),
          children: [
            Text(
              l10n.accountLogin_intro(service.name, service.host),
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _usernameController,
                      autofillHints: const [AutofillHints.username],
                      decoration: InputDecoration(
                        labelText: l10n.serverSettings_pyovmsUsernameLabel,
                        prefixIcon: const Icon(Icons.person_outline),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? l10n.serverSettings_usernameValidator
                          : null,
                      textInputAction: TextInputAction.next,
                      enabled: !_busy,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _passwordController,
                      autofillHints: const [AutofillHints.password],
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        labelText: l10n.serverSettings_pyovmsPasswordLabel,
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? l10n.a11y_showPassword
                              : l10n.a11y_hidePassword,
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                          onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (v) => v == null || v.isEmpty
                          ? l10n.serverSettings_passwordValidator
                          : null,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _login(passkey: false),
                      enabled: !_busy,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            if (_busy)
              Column(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(_status,
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center),
                ],
              )
            else ...[
              FilledButton.icon(
                icon: const Icon(Icons.login_outlined),
                label: Text(l10n.accountLogin_signIn),
                onPressed: () => _login(passkey: false),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.fingerprint),
                label: Text(l10n.serverSettings_passwordlessLoginButton),
                onPressed: () => _login(passkey: true),
              ),
              const SizedBox(height: 24),
              if (service.registerUrl != null)
                Center(
                  child: TextButton(
                    onPressed: () => _launch(service.registerUrl!),
                    child: Text(l10n.accountLogin_noAccount),
                  ),
                ),
              if (service.privacyUrl != null)
                Center(
                  child: TextButton(
                    onPressed: () => _launch(service.privacyUrl!),
                    child: Text(l10n.serverSettings_servicePrivacy,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: AppColors.textTertiary)),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
