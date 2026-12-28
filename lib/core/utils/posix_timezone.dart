/// Derives the module's `vehicle timezone` setting from the phone.
///
/// The firmware stores a **POSIX TZ string** (`CET-1CEST,M3.5.0,M10.5.0/3`),
/// because the module has no tzdata to resolve a name like `Europe/Berlin`.
///
/// It must survive the module's *parser*: ESP-IDF 3.3 misreads the `<+04>` bracket
/// form (see [_abbreviation]), so by default a zone without letter abbreviation is
/// named `STD`/`DST` and keeps its offset. Callers that know the module runs
/// ESP-IDF 5.x pass `bracketNames: true` for tzdata's own name.
///
/// Dart exposes only offset and name at an instant, never the rule, so a year is
/// scanned for offset changes, each bisected to the second and turned back into an
/// `Mm.w.d/h` rule. Exact for every zone whose rule is "the n-th weekday of a
/// month".
///
/// Not errors:
///  - **No transition in the year**: no DST, the bare name-and-offset form.
///  - **More than two offsets, or one unpaired change**: rules changed mid-year,
///    which one POSIX string cannot express. The current offset is written without
///    DST rather than half a rule.
library;

import 'package:flutter/foundation.dart';

/// The POSIX TZ string of the phone's current zone. [reference] fixes the year that
/// is scanned.
String posixTimeZoneForLocal(
    [DateTime? reference, bool bracketNames = false]) {
  final now = reference ?? DateTime.now();
  return posixTimeZoneFor(
    now.year,
    offsetAt: (utc) => utc.toLocal().timeZoneOffset,
    nameAt: (utc) => utc.toLocal().timeZoneName,
    bracketNames: bracketNames,
  );
}

/// [posixTimeZoneForLocal] over an injected zone, so tests can cover zones the test
/// machine is not in. The callbacks give the offset from UTC and the zone name at
/// an instant.
@visibleForTesting
String posixTimeZoneFor(
  int year, {
  required Duration Function(DateTime utc) offsetAt,
  required String Function(DateTime utc) nameAt,
  bool bracketNames = false,
}) {
  String nameFor(String reported, Duration offset, String fallback) =>
      _abbreviation(reported,
          bracketNames ? '<${_bracketOffset(offset)}>' : fallback);

  String fixed() {
    final midYear = DateTime.utc(year, 7);
    final offset = offsetAt(midYear);
    return '${nameFor(nameAt(midYear), offset, _stdFallback)}'
        '${_posixOffset(offset)}';
  }

  final transitions = _transitionsIn(year, offsetAt);
  if (transitions == null || transitions.length != 2) return fixed();

  // The larger offset is daylight saving time, in both hemispheres and for
  // half-hour shifts.
  final first = transitions[0];
  final second = transitions[1];
  final offsets = {first.before, first.after, second.before, second.after};
  if (offsets.length != 2) return fixed();
  final std = offsets.reduce((x, y) => x < y ? x : y);
  final dst = offsets.reduce((x, y) => x > y ? x : y);

  final start = first.after == dst ? first : second;
  final end = first.after == dst ? second : first;

  // Read a day clear of each transition, where the regime is unambiguous.
  const clear = Duration(days: 1);
  final stdName = nameFor(nameAt(end.instant.add(clear)), std, _stdFallback);
  final dstName = nameFor(nameAt(start.instant.add(clear)), dst, _dstFallback);

  // A one-hour shift is POSIX's default and is omitted.
  final dstPart = dst.inMinutes - std.inMinutes == 60
      ? dstName
      : '$dstName${_posixOffset(dst)}';

  return '$stdName${_posixOffset(std)}$dstPart'
      ',${_rule(start)},${_rule(end)}';
}

/// A UTC offset change and its instant.
class _Transition {
  const _Transition(this.instant, this.before, this.after);

  /// The first instant on which [after] applies.
  final DateTime instant;
  final Duration before;
  final Duration after;
}

/// The offset changes of [year], or null when there are more than two. Scanned day
/// by day, each change then bisected to the second; assumes no zone changes twice
/// within a day.
List<_Transition>? _transitionsIn(
    int year, Duration Function(DateTime utc) offsetAt) {
  final start = DateTime.utc(year).millisecondsSinceEpoch;
  final end = DateTime.utc(year + 1).millisecondsSinceEpoch;
  const day = Duration.millisecondsPerDay;

  Duration at(int ms) =>
      offsetAt(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));

  final found = <_Transition>[];
  var previousMs = start;
  var previous = at(start);
  for (var ms = start + day; ms < end; ms += day) {
    final offset = at(ms);
    if (offset != previous) {
      found.add(_bisect(previousMs, ms, previous, offset, at));
      if (found.length > 2) return null;
      previous = offset;
    }
    previousMs = ms;
  }
  return found;
}

/// The exact instant between [lowMs] and [highMs] at which the offset changes.
_Transition _bisect(int lowMs, int highMs, Duration low, Duration high,
    Duration Function(int ms) at) {
  var lo = lowMs;
  var hi = highMs;
  while (hi - lo > 1000) {
    final mid = lo + (hi - lo) ~/ 2;
    if (at(mid) == low) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return _Transition(
      DateTime.fromMillisecondsSinceEpoch(hi, isUtc: true), low, high);
}

/// One `Mm.w.d/h` rule from the transition instant. POSIX states the time in the
/// local time *in effect before the change*, so the instant is shifted by the old
/// offset; converting to local time would give 03:00 for a 02:00 spring-forward.
String _rule(_Transition transition) {
  final wall = transition.instant.add(transition.before);
  final month = wall.month;
  final day = wall.day;
  // DateTime.weekday is 1 (Monday) to 7 (Sunday); POSIX counts 0 (Sunday) to 6.
  final weekday = wall.weekday % 7;
  // Week 5 means "the last such weekday of the month", whether it has four or five.
  final week =
      day + 7 > _daysInMonth(wall.year, month) ? 5 : ((day - 1) ~/ 7) + 1;

  return 'M$month.$week.$weekday${_ruleTime(wall)}';
}

/// The `/h` suffix of a rule, omitted for the POSIX default of 02:00.
String _ruleTime(DateTime wall) {
  if (wall.hour == 2 && wall.minute == 0 && wall.second == 0) return '';
  if (wall.minute == 0 && wall.second == 0) return '/${wall.hour}';
  if (wall.second == 0) return '/${wall.hour}:${_two(wall.minute)}';
  return '/${wall.hour}:${_two(wall.minute)}:${_two(wall.second)}';
}

int _daysInMonth(int year, int month) =>
    DateTime.utc(year, month + 1).difference(DateTime.utc(year, month)).inDays;

/// The zone's own abbreviation, or [fallback] when it is not three or more letters.
/// [name] is the platform's `tm_zone`, which can be `+04` or `GMT+4`.
///
/// tzdata's bracket form for such zones (`<-04>4`) must not reach an ESP-IDF 3.3
/// module: newlib scans the name with `%10[^0-9,+-]`, reads name `<`, offset `-04`,
/// second name `>` and no rules, and ends up hours off with American DST dates,
/// without an error. `STD`/`DST` keeps the offset right at the cost of a
/// placeholder in `%Z`.
String _abbreviation(String name, String fallback) =>
    _abbreviationPattern.hasMatch(name) ? name : fallback;

final RegExp _abbreviationPattern = RegExp(r'^[A-Za-z]{3,}$');

/// Placeholder names for a zone without letters of its own.
const String _stdFallback = 'STD';
const String _dstFallback = 'DST';

/// The `+0530` inside a `<…>` name, with the ordinary sign. Only for modules known
/// to be new enough to read it.
String _bracketOffset(Duration offset) {
  final total = offset.inMinutes;
  final sign = total < 0 ? '-' : '+';
  final abs = total.abs();
  final hours = _two(abs ~/ 60);
  final minutes = abs % 60;
  return minutes == 0 ? '$sign$hours' : '$sign$hours${_two(minutes)}';
}

/// The POSIX offset field: how far local time is *behind* UTC, so the sign is the
/// opposite of the usual one.
String _posixOffset(Duration offset) {
  final total = -offset.inMinutes;
  final sign = total < 0 ? '-' : '';
  final abs = total.abs();
  final minutes = abs % 60;
  return minutes == 0
      ? '$sign${abs ~/ 60}'
      : '$sign${abs ~/ 60}:${_two(minutes)}';
}

String _two(int value) => value.toString().padLeft(2, '0');
