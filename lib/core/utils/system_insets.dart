import 'package:material_ui/material_ui.dart';

/// [base] plus the system navigation bar's height, for a scrolling list with an
/// explicit `padding`.
///
/// From `targetSdk` 36 Android always draws edge-to-edge, without opt-out. A
/// `ListView` without `padding` adds the inset itself; an explicit `padding`
/// switches that off. A constant cannot replace it: 48 dp is three-button
/// navigation only.
///
/// Not `SafeArea`, which would clip the viewport instead of letting content scroll
/// behind the translucent bar.
EdgeInsets withBottomSystemInset(BuildContext context, EdgeInsets base) {
  // viewPadding, not padding: `padding` is zero once something above consumed it and
  // collapses while the keyboard is up, which would make the list jump.
  final inset = MediaQuery.viewPaddingOf(context).bottom;
  return base.copyWith(bottom: base.bottom + inset);
}

/// The same for a `CustomScrollView`, whose slivers get no ambient padding: an
/// empty sliver of the bar's height plus [base], to go last in `slivers`.
Widget bottomSystemInsetSliver(BuildContext context, {double base = 0}) =>
    SliverToBoxAdapter(
      child: SizedBox(height: base + MediaQuery.viewPaddingOf(context).bottom),
    );
