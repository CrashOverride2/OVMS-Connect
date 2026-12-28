import 'package:flutter/widgets.dart';

/// Marks a subtree as the visible tab or a hidden one.
///
/// Every tab stays mounted in an `IndexedStack`, so a hidden one would still
/// rebuild on metric changes. The subscriptions in `metric_watch.dart` skip
/// registering while hidden; turning visible is itself a dependency change, so
/// the tab rebuilds with fresh values.
///
/// Absent means visible: a pushed route sits outside any tab.
class TabVisibility extends InheritedWidget {
  const TabVisibility({
    super.key,
    required this.isVisible,
    required super.child,
  });

  final bool isVisible;

  /// Whether the calling widget is inside the visible tab. Always call it: the
  /// rebuild on becoming visible re-registers the skipped subscriptions.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabVisibility>()?.isVisible ??
      true;

  /// [of] without the subscription, for code outside a build.
  static bool read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TabVisibility>()?.isVisible ??
      true;

  @override
  bool updateShouldNotify(TabVisibility oldWidget) =>
      isVisible != oldWidget.isVisible;
}
