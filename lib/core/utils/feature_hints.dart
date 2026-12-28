/// The one-off hints: which exist and which this install has shown. The overlay is
/// `presentation/widgets/feature_hint_overlay.dart`; nothing here needs a widget,
/// so the backup allowlist can name the key without importing a screen.
library;

import 'package:shared_preferences/shared_preferences.dart';

/// Which hints exist. The id is persisted in the seen list: the enum value may be
/// renamed, the id never.
enum FeatureHint {
  /// Console: the favorites strip, and the star and long press that fill it.
  consoleFavorites('console_favorites'),

  /// Home shell: notification bell, vehicle switcher, and the dashboard's action bar
  /// with its long press.
  homeOverview('home_overview'),

  /// Vehicle tab: the layout editor behind the pencil, the stage, and the direct
  /// WiFi link where a vehicle has one.
  homeVehicle('home_vehicle'),

  /// Map tab: the floating buttons and where their set is chosen.
  homeMap('home_map'),

  /// "More" tab: the metric search above the feature grid.
  homeMore('home_more'),

  /// Settings tab: the search for a single setting.
  homeSettings('home_settings'),

  /// Layout editor, on first entering edit mode: view switch, draggable overlays,
  /// and the add and export buttons.
  layoutEditor('layout_editor'),

  /// Commands screen: long press to customize, the dashboard slot editor and the
  /// custom command button.
  commandsCustomize('commands_customize'),

  /// Trip list: swipe to delete, and the statistics tabs.
  tripListSwipe('trip_list_swipe'),

  /// Charge log list: swipe to delete.
  chargeLogSwipe('charge_log_swipe'),

  /// Vehicle management: the direct link button on a row, and the button that asks
  /// the server for the account's vehicles.
  vehicleManagement('vehicle_management'),

  /// Dashboard fields editor: the drag handle and the preview.
  dashboardFields('dashboard_fields'),

  /// Climate scheduler: a day card, and the copy/clear menu.
  climateScheduler('climate_scheduler'),

  /// Notification list: the full text behind a tap, and the clear button.
  notifications('notifications'),

  /// Vehicle editor: the map icon grid, and the long press on an icon that picks its
  /// color.
  vehicleIconColor('vehicle_icon_color'),

  /// Firmware update page: the image list, where a tap selects the boot image, and
  /// the upload from the phone, which exists only on the direct link (the hint says
  /// so elsewhere).
  firmwareUpdate('firmware_update'),

  /// Module wifi page: a network row, whose tap changes the password.
  moduleWifi('module_wifi'),

  /// Every settings form under module configuration, once: a value in italics is a
  /// default, and clearing a field returns to it.
  moduleSettings('module_settings'),

  /// Locations page: the editor behind the add button, with the car's own position
  /// one tap away.
  moduleLocations('module_locations'),

  /// Trip list: the card of the running trip, which opens it live. Spent only when
  /// there is one.
  currentTrip('current_trip'),

  /// Timeline: its content, the tap and the swipe to delete. Spent only when it has
  /// an entry.
  timelineSwipe('timeline_swipe'),

  /// "More" tab: the timeline's entry. Spent only where the entry exists (a PyOVMS
  /// server).
  timelineEntry('timeline_entry'),

  /// Overview: the rearrangeable button grid, for an install that saw
  /// [homeOverview] without it. A fresh install spends this one with that hint.
  /// Spent only on a dashboard with a button to move.
  dashboardGrid('dashboard_grid'),

  /// Timeline: the source filter and the parked car's events. Spent only when an
  /// event is shown (a server with the event log).
  timelineEvents('timeline_events'),

  /// Dashboard fields: the vehicle status tab, for an install that saw
  /// [dashboardFields] without it. A fresh install spends this one with that hint.
  vehicleStatusTab('vehicle_status_tab'),

  /// Dashboard fields → vehicle status: the card as its own editor (tap to size and
  /// place, hold to drag). The drag step appears only with a reading to point at.
  /// Replaces the retired id `vehicle_status_card`.
  vehicleStatusEditor('vehicle_status_editor'),

  /// Overview: swiping the vehicle's name in the app bar switches vehicles, for an
  /// install that saw [homeOverview] with a switcher button. A fresh install spends
  /// this one with that hint. Spent only where that title is built: a phone with
  /// more than one vehicle. Replaces the retired id `vehicle_swipe`.
  vehicleTitleSwipe('vehicle_title_swipe'),

  /// Overview: pull down to refresh the readings, for an install that saw
  /// [homeOverview] with a refresh button. Spent with that hint on a fresh install,
  /// and only on a transport that can refresh.
  pullToRefresh('pull_to_refresh'),

  /// Overview: swiping a tab's body goes to the adjacent tab, for an install that saw
  /// [homeOverview] without it. Spent with that hint on a fresh install, and only
  /// with the bottom bar: the tablet's rail layout has no swipe.
  tabSwipe('tab_swipe'),

  /// Vehicle tab: the direct WiFi link in the connection line, for an install that
  /// saw [homeVehicle] with it in the app bar. Spent with that hint on a fresh
  /// install, and only for a vehicle with a direct link configured.
  directConnectLine('direct_connect_line');

  const FeatureHint(this.id);

  final String id;
}

/// The ids of the hints this install has shown. Excluded from the backup: a
/// restore would replay every hint or swallow newer ones.
const String prefsKeySeenFeatureHints = 'seen_feature_hints';

/// Whether this install has been offered the tour (the home tabs' hints in a row)
/// on its first start. Excluded from the backup like [prefsKeySeenFeatureHints].
const String prefsKeyFeatureTourOffered = 'feature_tour_offered';

/// Reads and writes the seen list. Takes the screen's preferences instance, so the
/// decision to show uses the same snapshot as the rest of its load.
class FeatureHintStore {
  FeatureHintStore._();

  static List<String> _seen(SharedPreferences prefs) =>
      prefs.getStringList(prefsKeySeenFeatureHints) ?? const [];

  static bool wasSeen(SharedPreferences prefs, FeatureHint hint) =>
      _seen(prefs).contains(hint.id);

  static Future<void> markSeen(SharedPreferences prefs, FeatureHint hint) async {
    final seen = _seen(prefs);
    if (seen.contains(hint.id)) return;
    await prefs.setStringList(prefsKeySeenFeatureHints, [...seen, hint.id]);
  }

  /// Marks every hint seen: the answer "no" to the tour on the first start. Undone
  /// by [reset].
  static Future<void> markAllSeen(SharedPreferences prefs) async {
    await prefs.setStringList(prefsKeySeenFeatureHints, [
      ..._seen(prefs),
      for (final hint in FeatureHint.values)
        if (!_seen(prefs).contains(hint.id)) hint.id,
    ]);
  }

  /// Forgets every hint, so each is shown again: Settings → Getting started → "Show
  /// hints again".
  static Future<void> reset(SharedPreferences prefs) async {
    await prefs.remove(prefsKeySeenFeatureHints);
  }
}
