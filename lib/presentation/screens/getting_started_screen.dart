import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ovms_connect/core/services/predefined_services.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/account_login_screen.dart';
import 'package:ovms_connect/presentation/screens/module_setup_wizard_screen.dart';
import 'package:ovms_connect/presentation/widgets/simple_markdown.dart';

/// The beginner's guide.
///
/// The text lives in `assets/docs/`, not in the ARB files, because the same
/// file is the source of the PDF version. [_load] falls back to English for a
/// locale without its own file.
///
/// Each step carries the button that performs it (register, sign in, set up).
/// [initialSection] opens the guide at a step; [showHintReset] is set by the
/// settings menu only, since on a first run no hint has been seen yet.
class GettingStartedScreen extends StatefulWidget {
  const GettingStartedScreen({
    super.key,
    this.initialSection,
    this.showHintReset = false,
  });

  static const registerSection = 'register';
  static const loginSection = 'login';
  static const setupSection = 'setup';
  static const hintsSection = 'hints';

  /// One of the section constants, or null for the top.
  final String? initialSection;

  /// Whether the guide ends in the card that resets the one-off hints.
  final bool showHintReset;

  @override
  State<GettingStartedScreen> createState() => _GettingStartedScreenState();
}

class _GettingStartedScreenState extends State<GettingStartedScreen> {
  /// The locales a guide exists for; every other one gets English.
  static const Set<String> _availableLocales = {'de', 'en', 'es', 'fr'};

  final Map<String, GlobalKey> _anchors = {
    GettingStartedScreen.registerSection: GlobalKey(),
    GettingStartedScreen.loginSection: GlobalKey(),
    GettingStartedScreen.setupSection: GlobalKey(),
    GettingStartedScreen.hintsSection: GlobalKey(),
  };

  String? _source;
  String? _loadedFor;
  bool _scrolled = false;

  /// The signed-in account, which decides whether steps 1 and 2 offer their
  /// buttons or report themselves done.
  String? _accountName;
  bool _signedIn = false;

  @override
  void initState() {
    super.initState();
    _readAccountState();
  }

  Future<void> _readAccountState() async {
    final prefs = await SharedPreferences.getInstance();
    final key = await SecureCredentialStore.readApiKey();
    if (!mounted) return;
    setState(() {
      _signedIn = ServerProfile.isPyovms.value && key != null && key.isNotEmpty;
      _accountName = prefs.getString('ovms_username');
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Here rather than in initState, so a language change while the screen is
    // open reloads the document.
    final language = Localizations.localeOf(context).languageCode;
    if (language != _loadedFor) _load(language);
  }

  Future<void> _load(String language) async {
    final locale = _availableLocales.contains(language) ? language : 'en';
    try {
      final text =
          await rootBundle.loadString('assets/docs/getting_started_$locale.md');
      if (!mounted) return;
      setState(() {
        _source = text;
        _loadedFor = language;
      });
    } catch (e) {
      appLog('GettingStartedScreen: could not load guide for $locale: $e');
      if (!mounted) return;
      setState(() {
        _source = '';
        _loadedFor = language;
      });
    }
    _scrollToInitialSection();
  }

  void _scrollToInitialSection() {
    final section = widget.initialSection;
    if (section == null || _scrolled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _anchors[section]?.currentContext;
      if (target == null || !mounted) return;
      _scrolled = true;
      Scrollable.ensureVisible(
        target,
        alignment: 0.05,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Forgets which one-off hints were shown, so each comes back on the next open
  /// of its screen.
  Future<void> _resetFeatureHints() async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    await FeatureHintStore.reset(await SharedPreferences.getInstance());
    messenger
        .showSnackBar(SnackBar(content: Text(l10n.settings_resetHintsDone)));
  }

  Widget _hintResetCard(AppLocalizations l10n) {
    return Card(
      key: _anchors[GettingStartedScreen.hintsSection],
      margin: const EdgeInsets.only(top: 24),
      child: ListTile(
        leading: Icon(Icons.tips_and_updates_outlined,
            color: AppColors.accentPrimary),
        title: Text(l10n.settings_resetHints),
        subtitle: Text(l10n.settings_resetHintsSub),
        trailing: const Icon(Icons.replay),
        onTap: _resetFeatureHints,
      ),
    );
  }

  Future<void> _launch(String url) async {
    if (!await launchUrl(Uri.parse(url),
        mode: LaunchMode.externalApplication)) {
      appLog('Could not launch $url');
    }
  }

  Widget _doneRow(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_outline, size: 18, color: AppColors.success),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }

  Widget _infoRow(String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 18, color: AppColors.info),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final source = _source;
    final registerUrl = defaultService.registerUrl;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.gettingStarted_title)),
      body: SafeArea(
        child: source == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding:
                    withBottomSystemInset(context, const EdgeInsets.all(16)),
                children: [
                  // One child, not two: the list builds lazily, and the card at the end
                  // must exist when a settings search scrolls to it.
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SimpleMarkdown(
                        source: source,
                        anchors: _anchors,
                        directives: {
                          // Each button stands in the step it performs; once signed in,
                          // steps 1 and 2 are shown as done.
                          'action:register': (context) => _signedIn
                              ? _doneRow(l10n.gettingStarted_loggedInAs(
                                  _accountName ?? defaultService.name))
                              : registerUrl == null
                                  ? const SizedBox.shrink()
                                  : OutlinedButton.icon(
                                      icon: const Icon(Icons.open_in_new,
                                          size: 18),
                                      label: Text(
                                          l10n.gettingStarted_registerAction),
                                      onPressed: () => _launch(registerUrl),
                                    ),
                          'action:login': (context) => _signedIn
                              ? _doneRow(l10n.gettingStarted_loggedInAs(
                                  _accountName ?? defaultService.name))
                              : FilledButton.icon(
                                  icon: const Icon(Icons.login_outlined),
                                  label: Text(l10n.gettingStarted_loginAction),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const AccountLoginScreen()),
                                  ).then((_) => _readAccountState()),
                                ),
                          // The wizard registers the vehicle on a PyOVMS server over HTTP
                          // first, so on a V2 server it cannot work.
                          'action:setup': (context) => ServerProfile.isV2.value
                              ? _infoRow(l10n.serverSettings_v2Notice)
                              : FilledButton.icon(
                                  icon: const Icon(Icons.play_arrow),
                                  label: Text(l10n.gettingStarted_setupEntry),
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) =>
                                            const ModuleSetupWizardScreen()),
                                  ),
                                ),
                        },
                      ),
                      if (widget.showHintReset) _hintResetCard(l10n),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}
