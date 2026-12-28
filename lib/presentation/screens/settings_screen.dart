import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/about_screen.dart';
import 'package:ovms_connect/presentation/screens/appearance_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/automation_help_screen.dart';
import 'package:ovms_connect/presentation/screens/getting_started_screen.dart';
import 'package:ovms_connect/presentation/screens/backup_restore_screen.dart';
import 'package:ovms_connect/presentation/screens/behavior_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/dashboard_fields_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/map_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/notifications_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/privacy_policy_screen.dart';
import 'package:ovms_connect/presentation/screens/pyovms_config_screen.dart';
import 'package:ovms_connect/presentation/screens/server_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/unit_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/developer_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/vehicle_management_screen.dart';
import 'package:ovms_connect/presentation/screens/whats_new_screen.dart';
import 'package:ovms_connect/presentation/widgets/factory_reset_dialog.dart';

class SettingsScreen extends StatefulWidget {
  final bool isTabletView;
  final Function(Widget screen, String title)? onSettingSelected;

  /// The search field's key for the home shell's one-off hint, which is drawn
  /// over the shell.
  final GlobalKey? hintSearchKey;

  const SettingsScreen({
    super.key,
    this.isTabletView = false,
    this.onSettingSelected,
    this.hintSearchKey,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    // The PyOVMS entry and the V2 notice depend on the server. Listen to `kind`,
    // not `isPyovms`: a switch from a plain broker to V2 leaves the latter
    // false, so its notifier never fires.
    ServerProfile.kind.addListener(_onServerProfileChanged);
  }

  void _onServerProfileChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ServerProfile.kind.removeListener(_onServerProfileChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final groups = _buildGroups(l10n);
    final hasQuery = _searchQuery.trim().isNotEmpty;
    final results =
        hasQuery ? _buildSearchResults(groups, _searchQuery) : const <_SettingsSearchEntry>[];

    final content = ListView(
      padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
      children: [
        _buildSearchField(context, l10n),
        const SizedBox(height: 12),
        // Limits of the V2 protocol: several settings are absent, and data only
        // arrives while the app is open.
        if (!hasQuery && ServerProfile.isV2.value) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.info.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.info),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.settings_v2ForegroundNotice,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!hasQuery)
          ...groups.map((group) => _buildGroupSection(context, group))
        else if (results.isEmpty)
          _buildNoResultsCard(context, l10n)
        else
          ...results.map((entry) => _buildSearchResultCard(context, entry)),
      ],
    );

    if (widget.isTabletView) {
      return content;
    }

    return Scaffold(body: content);
  }

  List<_SettingsGroup> _buildGroups(AppLocalizations l10n) {
    return [
      _SettingsGroup(
        title: l10n.settingsGroupConnectionTitle,
        subtitle: l10n.settingsGroupConnectionSub,
        entries: [
          _SettingsPage(
            title: l10n.settings_serverConnection,
            subtitle: l10n.settings_serverConnectionSub,
            icon: Icons.dns_outlined,
            screenBuilder: (target) =>
                ServerSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.serverSettings_serviceLabel,
                subtitle: l10n.serverSettings_customBrokerHint,
                highlightId: ServerSettingsScreen.brokerSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_customServerLabel,
                subtitle: l10n.serverSettings_customServerHint,
                highlightId: ServerSettingsScreen.customServerSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_portLabel,
                subtitle: l10n.serverSettings_portHint,
                highlightId: ServerSettingsScreen.portSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_mqttUsernameLabel,
                subtitle: l10n.serverSettings_usernameValidator,
                highlightId: ServerSettingsScreen.usernameSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_mqttPasswordLabel,
                subtitle: l10n.serverSettings_passwordValidator,
                highlightId: ServerSettingsScreen.passwordSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_useTls,
                subtitle: l10n.serverSettings_ignoreTlsErrorsSub,
                highlightId: ServerSettingsScreen.tlsSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_ignoreTlsErrors,
                subtitle: l10n.serverSettings_ignoreTlsErrorsSub,
                highlightId: ServerSettingsScreen.ignoreTlsSection,
              ),
              _SettingsOption(
                title: l10n.serverSettings_passwordlessLoginButton,
                subtitle: l10n.serverSettings_passwordlessPrompt,
                highlightId: ServerSettingsScreen.actionsSection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.vehicleManagement_title,
            subtitle: l10n.settings_vehicleManagementSub,
            icon: Icons.directions_car_outlined,
            screenBuilder: (target) =>
                VehicleManagementScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.vehicleManagement_newVehicleId,
                subtitle: l10n.vehicleManagement_newVehicleIdHint,
                highlightId: VehicleManagementScreen.addVehicleSection,
              ),
              _SettingsOption(
                title: l10n.vehicleManagement_savedVehicles,
                subtitle: l10n.vehicleManagement_tip,
                highlightId: VehicleManagementScreen.savedVehiclesSection,
              ),
              _SettingsOption(
                title: l10n.vehicleManagement_friendlyName,
                subtitle: l10n.vehicleManagement_tip,
                highlightId: VehicleManagementScreen.savedVehiclesSection,
              ),
              _SettingsOption(
                title: l10n.vehicleManagement_customTopic,
                subtitle: l10n.vehicleManagement_customTopicHint,
                highlightId: VehicleManagementScreen.savedVehiclesSection,
              ),
              _SettingsOption(
                title: l10n.vehicleManagement_visuals,
                subtitle:
                    '${l10n.vehicleManagement_model} • ${l10n.vehicleManagement_color}',
                highlightId: VehicleManagementScreen.savedVehiclesSection,
              ),
            ],
          ),
          // Server-side vehicle settings; a plain MQTT broker has no such API.
          if (ServerProfile.isPyovms.value)
            _SettingsPage(
              title: l10n.pyovmsConfig_title,
              subtitle: l10n.pyovmsConfig_subtitle,
              icon: Icons.cloud_sync_outlined,
              screenBuilder: (_) => const PyovmsConfigScreen(),
              options: [
                _SettingsOption(
                  title: l10n.pyovmsConfig_tripTracking,
                  subtitle: l10n.pyovmsConfig_tripTrackingDesc,
                ),
                _SettingsOption(
                  title: l10n.pyovmsConfig_chargeLogging,
                  subtitle: l10n.pyovmsConfig_chargeLoggingDesc,
                ),
                _SettingsOption(
                  title: l10n.pyovmsConfig_metricHistory,
                  subtitle: l10n.pyovmsConfig_metricHistoryDesc,
                ),
                _SettingsOption(
                  title: l10n.pyovmsConfig_sectionNotifications,
                  subtitle: l10n.pyovmsConfig_targetsDesc,
                ),
                _SettingsOption(
                  title: l10n.pyovmsConfig_dataLogs,
                  subtitle: l10n.pyovmsConfig_dataLogsDesc,
                ),
                _SettingsOption(
                  title: l10n.pyovmsConfig_crashLogs,
                  subtitle: l10n.pyovmsConfig_crashLogsDesc,
                ),
              ],
            ),
        ],
      ),
      _SettingsGroup(
        title: l10n.settingsGroupDisplayTitle,
        subtitle: l10n.settingsGroupDisplaySub,
        entries: [
          _SettingsPage(
            title: l10n.generalAppSettings_sectionAppearanceTitle,
            subtitle: l10n.generalAppSettings_sectionAppearanceSub,
            icon: Icons.palette_outlined,
            screenBuilder: (target) =>
                AppearanceSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.generalAppSettings_themeTitle,
                subtitle: l10n.generalAppSettings_themeDesc,
                highlightId: AppearanceSettingsScreen.themeSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_fontFamilyTitle,
                subtitle: l10n.generalAppSettings_fontFamilyDesc,
                highlightId: AppearanceSettingsScreen.fontSection,
              ),
              _SettingsOption(
                title: l10n.metric_layoutTitle,
                subtitle: l10n.metric_layoutDesc,
                highlightId: AppearanceSettingsScreen.metricLayoutSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_languageTitle,
                subtitle: l10n.generalAppSettings_languageDesc,
                highlightId: AppearanceSettingsScreen.languageSection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.generalAppSettings_sectionMapTitle,
            subtitle: l10n.generalAppSettings_sectionMapSub,
            icon: Icons.map_outlined,
            screenBuilder: (target) =>
                MapSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.generalAppSettings_mapProviderTitle,
                subtitle: l10n.generalAppSettings_mapProviderDesc,
                highlightId: MapSettingsScreen.mapProviderSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_mapStyleTitle,
                subtitle: l10n.generalAppSettings_mapStyleDesc,
                highlightId: MapSettingsScreen.mapProviderSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_mapLabelSizeTitle,
                subtitle: l10n.generalAppSettings_mapLabelSizeDesc,
                highlightId: MapSettingsScreen.mapProviderSection,
              ),
              _SettingsOption(
                title: l10n.map_chargePointsLimitTitle,
                subtitle: l10n.map_chargePointsLimitDesc,
                highlightId: MapSettingsScreen.mapProviderSection,
              ),
              _SettingsOption(
                title: l10n.map_buttonVisibilityTitle,
                subtitle: l10n.map_buttonVisibilityDesc,
                highlightId: MapSettingsScreen.mapProviderSection,
              ),
              _SettingsOption(
                title: l10n.map_clearCache,
                subtitle: l10n.map_clearCacheDescription,
                highlightId: MapSettingsScreen.cacheSection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.settings_dashboardFields,
            subtitle: l10n.settings_dashboardFieldsSub,
            icon: Icons.dashboard_customize_outlined,
            screenBuilder: (target) =>
                DashboardFieldsSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.dashboard_chargingDetailsTitle,
                subtitle: l10n.dashboardFields_chargingTab,
              ),
              _SettingsOption(
                title: l10n.dashboard_drivingTripDetailsTitle,
                subtitle: l10n.dashboardFields_drivingTab,
              ),
              _SettingsOption(
                title: l10n.dashboard_generatorDetailsTitle,
                subtitle: l10n.dashboardFields_generatorTab,
              ),
              _SettingsOption(
                title: l10n.dashboardFields_batteryCard,
                subtitle: l10n.dashboardFields_batteryTab,
              ),
              _SettingsOption(
                title: l10n.commands_configDashboard,
                subtitle: l10n.dashboardFields_buttonsTab,
                highlightId: DashboardFieldsSettingsScreen.buttonsSection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.settings_unitPrefs,
            subtitle: l10n.settings_unitPrefsSub,
            icon: Icons.straighten_outlined,
            screenBuilder: (target) =>
                UnitSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.unit_measurementSystemTitle,
                subtitle: l10n.unit_measurementSystemDesc,
                highlightId: UnitSettingsScreen.unitSystemSection,
              ),
              _SettingsOption(
                title: l10n.unit_temperatureTitle,
                subtitle: l10n.unit_temperatureDesc,
                highlightId: UnitSettingsScreen.temperatureSection,
              ),
              _SettingsOption(
                title: l10n.unit_pressureTitle,
                subtitle: l10n.unit_pressureDesc,
                highlightId: UnitSettingsScreen.pressureSection,
              ),
              _SettingsOption(
                title: l10n.unit_consumptionTitle,
                subtitle: l10n.unit_consumptionDesc,
                highlightId: UnitSettingsScreen.consumptionSection,
              ),
            ],
          ),
        ],
      ),
      _SettingsGroup(
        title: l10n.settingsGroupBehaviorTitle,
        subtitle: l10n.settingsGroupBehaviorSub,
        entries: [
          _SettingsPage(
            title: l10n.generalAppSettings_sectionBehaviorTitle,
            subtitle: l10n.generalAppSettings_sectionBehaviorSub,
            icon: Icons.speed_outlined,
            screenBuilder: (target) =>
                BehaviorSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.generalAppSettings_metricRefreshMethod,
                subtitle: l10n.generalAppSettings_metricRefreshMethodDesc,
                highlightId: BehaviorSettingsScreen.metricRefreshSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_refreshDelayTitle,
                subtitle: l10n.generalAppSettings_refreshDelayDesc,
                highlightId: BehaviorSettingsScreen.refreshDelaySection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_statsBarModeTitle,
                subtitle: l10n.generalAppSettings_statsBarModeDesc,
                highlightId: BehaviorSettingsScreen.statisticsSection,
              ),
              _SettingsOption(
                title: l10n.generalAppSettings_keepScreenOnTitle,
                subtitle: l10n.generalAppSettings_keepScreenOnDesc,
                highlightId: BehaviorSettingsScreen.displaySection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.generalAppSettings_sectionNotificationsTitle,
            subtitle: l10n.generalAppSettings_sectionNotificationsSub,
            icon: Icons.notifications_outlined,
            screenBuilder: (target) =>
                NotificationsSettingsScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.settings_pushNotifications_title,
                subtitle: l10n.settings_pushNotifications_service,
                highlightId:
                    NotificationsSettingsScreen.notificationsSection,
              ),
            ],
          ),
        ],
      ),
      _SettingsGroup(
        title: l10n.settingsGroupHelpTitle,
        subtitle: l10n.settingsGroupHelpSub,
        entries: [
          _SettingsPage(
            title: l10n.gettingStarted_title,
            subtitle: l10n.settings_gettingStartedSub,
            icon: Icons.school_outlined,
            screenBuilder: (target) => GettingStartedScreen(
              initialSection: target,
              showHintReset: true,
            ),
            // The hint reset is at the end of the guide; keep it findable here.
            options: [
              _SettingsOption(
                title: l10n.settings_resetHints,
                subtitle: l10n.settings_resetHintsSub,
                highlightId: GettingStartedScreen.hintsSection,
              ),
            ],
          ),
          _SettingsPage(
            title: l10n.automationHelp_title,
            subtitle: l10n.settings_automationHelpSub,
            icon: Icons.auto_awesome_outlined,
            screenBuilder: (_) => const AutomationHelpScreen(),
            options: const [],
          ),
          // In every build: users asked for a log switch the recording on here.
          _SettingsPage(
            title: l10n.settings_developer,
            subtitle: l10n.settings_developerSub,
            icon: Icons.bug_report_outlined,
            screenBuilder: (_) => const DeveloperSettingsScreen(),
            options: [
              _SettingsOption(
                title: l10n.developer_modeTitle,
                subtitle: l10n.developer_modeDesc,
              ),
              _SettingsOption(
                title: l10n.developer_logTitle,
                subtitle: l10n.developer_logDesc,
              ),
            ],
          ),
        ],
      ),
      // Read once and rarely revisited, so its cards are one line each.
      _SettingsGroup(
        title: l10n.settingsGroupAboutTitle,
        subtitle: l10n.settingsGroupAboutSub,
        compact: true,
        entries: [
          _SettingsPage(
            title: l10n.whatsNew_title,
            subtitle: l10n.settings_whatsNewSub,
            icon: Icons.new_releases_outlined,
            screenBuilder: (_) => const WhatsNewScreen(),
            options: const [],
          ),
          _SettingsPage(
            title: l10n.settings_privacyPolicy,
            subtitle: l10n.settings_privacyPolicySub,
            icon: Icons.policy_outlined,
            screenBuilder: (_) => const PrivacyPolicyScreen(),
            options: const [],
          ),
          _SettingsPage(
            title: l10n.settings_about,
            subtitle: l10n.settings_aboutSub,
            icon: Icons.info_outline,
            screenBuilder: (_) => const AboutScreen(),
            options: const [],
          ),
        ],
      ),
      _SettingsGroup(
        title: l10n.settingsGroupDataTitle,
        subtitle: l10n.settingsGroupDataSub,
        entries: [
          // Not behind `isPyovms`: the screen hides its own server sections, and
          // file export/import exists everywhere.
          _SettingsPage(
            title: l10n.backup_title,
            subtitle: l10n.backup_subtitle,
            icon: Icons.settings_backup_restore_outlined,
            screenBuilder: (target) =>
                BackupRestoreScreen(initialSection: target),
            options: [
              _SettingsOption(
                title: l10n.backup_autoTitle,
                subtitle: l10n.backup_indexAutoSub,
                highlightId: BackupRestoreScreen.autoSection,
              ),
              _SettingsOption(
                title: l10n.backup_serverTitle,
                subtitle: l10n.backup_indexServerSub,
                highlightId: BackupRestoreScreen.serverSection,
              ),
              _SettingsOption(
                title: l10n.backup_export,
                subtitle: l10n.backup_indexFileSub,
                highlightId: BackupRestoreScreen.fileSection,
              ),
              _SettingsOption(
                title: l10n.backup_import,
                subtitle: l10n.backup_indexFileSub,
                highlightId: BackupRestoreScreen.fileSection,
              ),
              _SettingsOption(
                title: l10n.backup_indexRestore,
                subtitle: l10n.backup_indexRestoreSub,
                highlightId: BackupRestoreScreen.serverSection,
              ),
            ],
          ),
          // Destructive: last, in the danger color and without a chevron, because
          // a tap asks and then erases instead of opening a page.
          _SettingsPage(
            title: l10n.settings_factoryReset,
            subtitle: l10n.settings_factoryResetSub,
            icon: Icons.restart_alt,
            action: confirmAndRunFactoryReset,
            danger: true,
            options: const [],
          ),
        ],
      ),
    ];
  }

  List<_SettingsSearchEntry> _buildSearchResults(
      List<_SettingsGroup> groups, String query) {
    final normalizedTerms = _normalize(query)
        .split(' ')
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    final results = <_SettingsSearchEntry>[];

    for (final group in groups) {
      for (final page in group.entries) {
        results.add(
          _SettingsSearchEntry(
            groupTitle: group.title,
            page: page,
            option: _SettingsOption(
              title: page.title,
              subtitle: page.subtitle,
            ),
          ),
        );

        for (final option in page.options) {
          results.add(
            _SettingsSearchEntry(
              groupTitle: group.title,
              page: page,
              option: option,
            ),
          );
        }
      }
    }

    final filtered = results.where((entry) {
      final haystack = _normalize([
        entry.groupTitle,
        entry.page.title,
        entry.page.subtitle,
        entry.option.title,
        entry.option.subtitle,
      ].join(' '));
      return normalizedTerms.every(haystack.contains);
    }).toList();

    filtered.sort((a, b) {
      final aIsPage = a.option.title == a.page.title;
      final bIsPage = b.option.title == b.page.title;
      if (aIsPage != bIsPage) {
        return aIsPage ? 1 : -1;
      }
      return a.option.title.compareTo(b.option.title);
    });

    return filtered;
  }

  Widget _buildSearchField(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Card(
      key: widget.hintSearchKey,
      elevation: theme.cardTheme.elevation,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      margin: theme.cardTheme.margin,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: l10n.settingsSearchHint,
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: l10n.a11y_clearSearch,
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                    icon: const Icon(Icons.close),
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupSection(BuildContext context, _SettingsGroup group) {
    final theme = Theme.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: 2),
              Text(group.subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        ...group.entries.map((entry) =>
            _buildSettingsItem(context, page: entry, compact: group.compact)),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: content,
    );
  }

  /// One card of the menu; all cards are the same height. The title is one line,
  /// shrunk to fit, and the subtitle always takes two lines. A [compact] card has
  /// the title alone.
  ///
  /// The lines are reserved instead of fixing the tile height, which would have
  /// to be recomputed per font and text scale; `ListTile` also top-aligns content
  /// taller than its default.
  Widget _buildMenuCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required bool chevron,
    required VoidCallback onTap,
    bool compact = false,
  }) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleMedium?.copyWith(
      color: chevron ? AppColors.textPrimary : color,
    );
    return Card(
      elevation: theme.cardTheme.elevation,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      margin: theme.cardTheme.margin,
      child: ListTile(
        leading: Icon(icon, color: color),
        title: _ReservedLines(
          lines: 1,
          style: titleStyle,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(title, maxLines: 1, style: titleStyle),
          ),
        ),
        subtitle: compact
            ? null
            : _ReservedLines(
                lines: 2,
                // A one-line subtitle stays under the title.
                alignment: AlignmentDirectional.topStart,
                child: Text(subtitle,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
        trailing: chevron
            ? Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: AppColors.textTertiary,
              )
            : null,
        onTap: onTap,
      ),
    );
  }

  Widget _buildNoResultsCard(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Icon(
              Icons.search_off_outlined,
              color: AppColors.textTertiary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.settingsSearchNoResults,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResultCard(
      BuildContext context, _SettingsSearchEntry entry) {
    final theme = Theme.of(context);
    final isDirectSetting = entry.option.highlightId != null;
    return Card(
      elevation: theme.cardTheme.elevation,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      margin: theme.cardTheme.margin,
      child: ListTile(
        leading: Icon(
          isDirectSetting ? Icons.tune_outlined : entry.page.icon,
          color: entry.page.danger
              ? AppColors.danger
              : AppColors.accentPrimary.withValues(alpha: 0.8),
        ),
        title: Text(
          entry.option.title,
          style: theme.textTheme.titleMedium?.copyWith(
              color: entry.page.danger
                  ? AppColors.danger
                  : AppColors.textPrimary),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 4),
            Text(entry.option.subtitle),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildTag(context, entry.groupTitle),
                _buildTag(
                  context,
                  entry.page.title,
                  icon: isDirectSetting
                      ? Icons.subdirectory_arrow_right_rounded
                      : null,
                  emphasized: isDirectSetting,
                ),
              ],
            ),
          ],
        ),
        trailing: entry.page.isAction
            ? null
            : Icon(
                isDirectSetting
                    ? Icons.my_location_rounded
                    : Icons.arrow_forward_ios_rounded,
                size: 16,
                color: isDirectSetting
                    ? theme.colorScheme.primary
                    : AppColors.textTertiary,
              ),
        onTap: () => _openScreen(context, entry.page,
            highlightId: entry.option.highlightId),
      ),
    );
  }

  Widget _buildTag(
    BuildContext context,
    String label, {
    IconData? icon,
    bool emphasized = false,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: emphasized
            ? theme.colorScheme.primary.withValues(alpha: 0.2)
            : theme.colorScheme.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: emphasized
            ? Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.35),
              )
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: theme.colorScheme.primary),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: emphasized ? theme.colorScheme.primary : null,
              fontWeight: emphasized ? FontWeight.w600 : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsItem(
    BuildContext context, {
    required _SettingsPage page,
    bool compact = false,
  }) {
    return _buildMenuCard(
      context,
      icon: page.icon,
      title: page.title,
      subtitle: page.subtitle,
      color: page.danger
          ? AppColors.danger
          : AppColors.accentPrimary.withValues(alpha: 0.8),
      chevron: !page.isAction,
      compact: compact,
      onTap: () => _openScreen(context, page),
    );
  }

  void _openScreen(
    BuildContext context,
    _SettingsPage page, {
    String? highlightId,
  }) {
    final action = page.action;
    if (action != null) {
      action(context);
      return;
    }
    if (widget.onSettingSelected != null) {
      widget.onSettingSelected!(page.screenBuilder!(highlightId), page.title);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => page.screenBuilder!(highlightId),
      ),
    );
  }

  String _normalize(String value) => value.toLowerCase().trim();
}

class _SettingsGroup {
  final String title;
  final String subtitle;
  final List<_SettingsPage> entries;

  /// Cards with the title alone; the subtitles are still searched.
  final bool compact;

  const _SettingsGroup({
    required this.title,
    required this.subtitle,
    required this.entries,
    this.compact = false,
  });
}

/// One entry of the menu: a page to open, or an [action] instead of
/// [screenBuilder]. An action is drawn without the chevron, a [danger] entry in
/// the danger color.
class _SettingsPage {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget Function(String? highlightId)? screenBuilder;
  final void Function(BuildContext context)? action;
  final bool danger;
  final List<_SettingsOption> options;

  const _SettingsPage({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.screenBuilder,
    this.action,
    this.danger = false,
    required this.options,
  }) : assert((screenBuilder == null) != (action == null),
            'an entry opens a page or runs an action, not both and not neither');

  bool get isAction => action != null;
}

class _SettingsOption {
  final String title;
  final String subtitle;
  final String? highlightId;

  const _SettingsOption({
    required this.title,
    required this.subtitle,
    this.highlightId,
  });
}

class _SettingsSearchEntry {
  final String groupTitle;
  final _SettingsPage page;
  final _SettingsOption option;

  const _SettingsSearchEntry({
    required this.groupTitle,
    required this.page,
    required this.option,
  });
}

/// [child] at the height of exactly [lines] lines, taken from a blank of that
/// many lines in the same style, so it follows font and text scale. The child
/// must stay within the count (`maxLines` or a `FittedBox`).
class _ReservedLines extends StatelessWidget {
  const _ReservedLines({
    required this.lines,
    required this.child,
    this.style,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final int lines;
  final Widget child;
  final TextStyle? style;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: alignment,
      children: [
        Text('\n' * (lines - 1), maxLines: lines, style: style),
        child,
      ],
    );
  }
}
