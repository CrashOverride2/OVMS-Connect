import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/utils/release_notes.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/simple_markdown.dart';

/// Shows the running version's release notes once, on the first start after an
/// update.
///
/// Nothing is shown or marked seen when the version is unknown or has no notes.
/// Marked seen before the dialog opens, so a killed app does not show it again.
/// Returns once the dialog is dismissed, or at once when there was none, so a
/// caller can sequence what follows.
Future<void> maybeShowWhatsNew(
    BuildContext context, SharedPreferences prefs) async {
  final version = await ReleaseNotes.currentVersion();
  if (version == null || ReleaseNotes.wasSeen(prefs, version)) return;
  if (!context.mounted) return;

  final language = Localizations.localeOf(context).languageCode;
  final note =
      ReleaseNotes.sectionFor(await ReleaseNotes.load(language), version);
  if (note == null || !context.mounted) return;

  await ReleaseNotes.markSeen(prefs, version);
  if (!context.mounted) return;
  await showWhatsNewDialog(context, note);
}

/// One version's release notes in a dialog, scrollable and capped in width on a
/// tablet.
Future<void> showWhatsNewDialog(BuildContext context, ReleaseNote note) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(l10n.whatsNew_titleVersion(note.version)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            child: SimpleMarkdown(source: note.body),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.common_ok),
          ),
        ],
      );
    },
  );
}

/// Every version's notes, newest first (Settings → Support → What's new).
class WhatsNewScreen extends StatefulWidget {
  const WhatsNewScreen({super.key});

  @override
  State<WhatsNewScreen> createState() => _WhatsNewScreenState();
}

class _WhatsNewScreenState extends State<WhatsNewScreen> {
  List<ReleaseNote>? _notes;
  String? _loadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Here rather than in initState, so a language change while the screen is
    // open reloads the document.
    final language = Localizations.localeOf(context).languageCode;
    if (language != _loadedFor) _load(language);
  }

  Future<void> _load(String language) async {
    final notes = ReleaseNotes.parse(await ReleaseNotes.load(language));
    if (!mounted) return;
    setState(() {
      _notes = notes;
      _loadedFor = language;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final notes = _notes;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.whatsNew_title)),
      body: SafeArea(
        child: notes == null
            ? const Center(child: CircularProgressIndicator())
            : notes.isEmpty
                ? Center(child: Text(l10n.whatsNew_empty))
                : ListView(
                    padding: withBottomSystemInset(
                        context, const EdgeInsets.all(16)),
                    children: [
                      for (final note in notes) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            note.version,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        SimpleMarkdown(source: note.body),
                        if (note != notes.last)
                          const Divider(height: 32),
                      ],
                    ],
                  ),
      ),
    );
  }
}
