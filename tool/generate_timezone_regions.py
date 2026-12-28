#!/usr/bin/env python3
"""Regenerate lib/core/utils/timezone_regions.dart from the system's tzdata.

An OVMS module has no tzdata: `vehicle timezone` is a plain POSIX TZ string (see
lib/core/utils/posix_timezone.dart), so the app carries a lookup table. Each
rule comes from the POSIX string at the end of a TZif v2+ file, the region list
and country codes from zone.tab.

Usage:  python3 tool/generate_timezone_regions.py [--zoneinfo /usr/share/zoneinfo]
"""

from __future__ import annotations

import argparse
import collections
import datetime
import pathlib
import re
import sys
import zoneinfo

OUT = pathlib.Path(__file__).resolve().parent.parent / 'lib/core/utils/timezone_regions.dart'


def posix_footer(path: pathlib.Path) -> str | None:
    """The POSIX TZ string a TZif v2+ file ends with."""
    raw = path.read_bytes()
    if not raw.startswith(b'TZif') or raw[4:5] == b'\0':
        return None  # v1 files carry no footer
    tail = raw.rstrip(b'\n').rsplit(b'\n', 1)[-1]
    try:
        text = tail.decode('ascii')
    except UnicodeDecodeError:
        return None
    return text or None


MODULE_NATIVE = re.compile(
    r'^(<[+-]?\w+>|[A-Za-z]{3,10})[+-]?\d{1,2}(:\d{2}){0,2}'
    r'((<[+-]?\w+>|[A-Za-z]{3,10})([+-]?\d{1,2}(:\d{2}){0,2})?'
    r'(,M\d{1,2}\.\d\.\d(/\d{1,3}(:\d{2}){0,2})?){2})?$')

MODULE_SAFE = re.compile(
    r'^[A-Za-z]{3,10}[+-]?\d{1,2}(:\d{2}){0,2}'
    r'([A-Za-z]{3,10}([+-]?\d{1,2}(:\d{2}){0,2})?'
    r'(,M\d{1,2}\.\d\.\d(/\d{1,3}(:\d{2}){0,2})?){2})?$')


def fix_rule_time(posix: str) -> str:
    """Rewrite a negative rule hour, which no OVMS firmware can read.

    `M3.5.0/-1` (Greenland) is scanned with `/%hu`, which turns the `-` into
    65535 hours, so daylight saving never starts. `/0` is an hour out on a
    single night. Affects ESP-IDF 3.3 and 5.x, so it applies to every form.
    """
    return re.sub(r'/-\d+(:\d{2})*', '/0', posix)


def plain_names(posix: str) -> str:
    """Replace the `<+04>` bracket names, which only newer firmware can read.

    ESP-IDF 5.x parses the bracket form (newlib 4.1.0 with Espressif's patches),
    but the 3.3.x line of the official 3.3 releases scans the name with
    `%10[^0-9,+-]`: `<-04>4` becomes the name `<`, the offset `-04` and no rules,
    i.e. four hours the wrong side of UTC with American DST dates, unreported.

    Only the offset sets the clock; the name is what `%Z` prints. The app writes
    this form to any module not known to read the other.
    """
    def name(match: 're.Match[str]') -> str:
        return 'STD' if match.start() == 0 else 'DST'

    return re.sub(r'<[^>]*>', name, posix)



# Checking a rule against the real zone: a TZif footer states the rule after the
# file's enumerated transitions, which is wrong today for a zone that enumerates
# its changes. Africa/Casablanca's footer says UTC+0, but Morocco is on UTC+1
# except during Ramadan.
#
# So every rule is compared with tzdata over the coming two years and kept only
# if it agrees; otherwise the offset the zone spends most of its time on is used.

RULE = re.compile(r'^M(\d{1,2})\.(\d)\.(\d)'
                  r'(?:/(\d{1,3})(?::(\d{2}))?(?::(\d{2}))?)?$')

TZ_STRING = re.compile(
    r'^([A-Za-z]{3,10})([+-]?\d{1,2})(?::(\d{2}))?(?::\d{2})?'
    r'(?:([A-Za-z]{3,10})([+-]?\d{1,2}(?::\d{2})?(?::\d{2})?)?'
    r'(?:,([^,]+),([^,]+))?)?$')


def _minutes(hours: str, mins: str | None) -> int:
    """A POSIX offset field as minutes east of UTC; the sign is inverted."""
    total = abs(int(hours)) * 60 + int(mins or 0)
    return -total if int(hours) >= 0 else total


def _transition(year: int, rule: str, before: int) -> datetime.datetime:
    """The UTC instant of one `Mm.w.d/h` rule, given the offset before it."""
    match = RULE.match(rule)
    if not match:
        raise ValueError(rule)
    month, week, weekday = (int(match.group(i)) for i in (1, 2, 3))
    hh = int(match.group(4) or 2)
    mm = int(match.group(5) or 0)
    ss = int(match.group(6) or 0)
    first = datetime.date(year, month, 1)
    # POSIX counts weekdays from Sunday, date.weekday() from Monday.
    delta = (weekday - (first.weekday() + 1) % 7) % 7
    day = first + datetime.timedelta(days=delta + 7 * (week - 1))
    while day.month != month:  # "the fifth" means "the last"
        day -= datetime.timedelta(days=7)
    wall = datetime.datetime.combine(day, datetime.time()) + datetime.timedelta(
        hours=hh, minutes=mm, seconds=ss)
    return wall - datetime.timedelta(minutes=before)


def offset_of(posix: str, utc: datetime.datetime) -> int:
    """What [posix] says the offset is at [utc], in minutes east of UTC."""
    match = TZ_STRING.match(posix)
    if not match:
        raise ValueError(posix)
    std = _minutes(match.group(2), match.group(3))
    if match.group(4) is None:
        return std
    if match.group(5):
        parts = re.match(r'^([+-]?\d{1,2})(?::(\d{2}))?', match.group(5))
        dst = _minutes(parts.group(1), parts.group(2))
    else:
        dst = std + 60  # POSIX assumes an hour when the DST offset is left out
    start = _transition(utc.year, match.group(6), std)
    end = _transition(utc.year, match.group(7), dst)
    if start < end:  # northern hemisphere
        return dst if start <= utc < end else std
    return dst if (utc >= start or utc < end) else std


def disagreements(zone: str, posix: str, days: int = 730) -> int:
    """Days in the coming [days] on which [posix] and tzdata differ."""
    where = zoneinfo.ZoneInfo(zone)
    at = datetime.datetime.now(datetime.timezone.utc).replace(
        hour=12, minute=0, second=0, microsecond=0)
    wrong = 0
    for _ in range(days):
        actual = at.astimezone(where).utcoffset().total_seconds() // 60
        if actual != offset_of(posix, at.replace(tzinfo=None)):
            wrong += 1
        at += datetime.timedelta(days=1)
    return wrong


def dominant_offset(zone: str, days: int = 730) -> int:
    """The offset the zone spends most of the coming [days] on, in minutes."""
    where = zoneinfo.ZoneInfo(zone)
    at = datetime.datetime.now(datetime.timezone.utc)
    seen: collections.Counter = collections.Counter()
    for _ in range(days):
        seen[at.astimezone(where).utcoffset().total_seconds() // 60] += 1
        at += datetime.timedelta(days=1)
    return int(seen.most_common(1)[0][0])


def fixed_rule(minutes: int) -> str:
    """A no-DST POSIX string for an offset given in minutes east of UTC."""
    total = -minutes
    sign = '-' if total < 0 else ''
    hh, mm = divmod(abs(total), 60)
    return f'STD{sign}{hh}' if mm == 0 else f'STD{sign}{hh}:{mm:02d}'


def collect(root: pathlib.Path) -> list[tuple[str, str, str, int, str | None]]:
    """(name, POSIX rule, country, rank within that country, native rule).

    The native rule is tzdata's own, kept only where it differs (zones without a
    letter abbreviation); it is written to a module whose firmware can read it.

    zone.tab lists a country's primary zone first (`ES Europe/Madrid` before
    `ES Africa/Ceuta`), the only hint which of several cities sharing a rule to
    name. Kept as a rank, because the table is sorted by name for the picker.
    """
    tab = root / 'zone.tab'
    seen: dict[str, int] = {}
    inexact: list[tuple[str, str, int]] = []
    zones: list[tuple[str, str, str, int]] = []
    for line in tab.read_text(encoding='utf-8').splitlines():
        if not line or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 3:
            continue
        country, name = parts[0], parts[2]
        posix = posix_footer(root / name)
        if posix:
            native = fix_rule_time(posix)
            posix = plain_names(native)
            if not MODULE_SAFE.match(posix) or not MODULE_NATIVE.match(native):
                print(f'{name}: {posix!r} is not a rule the module can parse',
                      file=sys.stderr)
                return []
            wrong = disagreements(name, posix)
            if wrong:
                replacement = fixed_rule(dominant_offset(name))
                still = disagreements(name, replacement)
                if still < wrong:
                    print(f'{name}: rewritten to {replacement} — the footer '
                          f'{posix} disagrees with tzdata on {wrong} of the '
                          f'next 730 days, this one on {still}',
                          file=sys.stderr)
                    posix, native, wrong = replacement, replacement, still
                if wrong:
                    inexact.append((name, posix, wrong))
            rank = seen.get(country, 0)
            seen[country] = rank + 1
            zones.append((name, posix, country, rank,
                          native if native != posix else None))
    # UTC belongs to no country and so is not in zone.tab.
    zones.append(('UTC', 'UTC0', '', 0, None))
    zones.sort(key=lambda z: z[0])
    for name, posix, wrong in inexact:
        print(f'{name}: {posix} is out on {wrong} of the next 730 days — '
              f'tzdata has no recurring rule that fits', file=sys.stderr)
    print(f'{len(zones) - len(inexact)} of {len(zones)} zones agree with '
          f'tzdata on every one of the next 730 days', file=sys.stderr)
    return zones


def dart_string(value: str) -> str:
    return "'" + value.replace('\\', r'\\').replace("'", r"\'") + "'"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument('--zoneinfo', default='/usr/share/zoneinfo')
    args = parser.parse_args()
    zoneinfo = pathlib.Path(args.zoneinfo)
    version_file = zoneinfo / '+VERSION'
    version = version_file.read_text().strip() if version_file.exists() else 'unknown'

    zones = collect(zoneinfo)
    if len(zones) < 100:
        print(f'only {len(zones)} zones found in {zoneinfo} — refusing to write',
              file=sys.stderr)
        return 1

    rows = ',\n'.join(
        '  TimeZoneRegion({}, {}, {}, {}{})'.format(
            dart_string(name), dart_string(posix), dart_string(country), rank,
            '' if native is None else ', ' + dart_string(native))
        for name, posix, country, rank, native in zones)

    OUT.write_text(f'''/// Region names for the module's POSIX time zone setting.
///
/// Generated by `tool/generate_timezone_regions.py` from tzdata {version} —
/// do not edit by hand. Rerun it when a zone changes its rules.
///
/// The module has no tzdata (see [posixTimeZoneForLocal] in
/// `posix_timezone.dart`), so `vehicle timezone` is a POSIX TZ string. This table
/// maps it to region names for the wizard and for `vehicle timezone_region`, from
/// which the module's own web interface shows the selection.
library;

/// One IANA region, its POSIX rule and its country. The country breaks ties: half
/// of Europe shares `CET-1CEST,M3.5.0,M10.5.0/3`.
class TimeZoneRegion {{
  const TimeZoneRegion(this.name, this.posix, this.country, this.rank,
      [this.nativePosix]);

  /// The IANA name, e.g. `Europe/Berlin`.
  final String name;

  /// The POSIX TZ string any OVMS firmware can read, e.g.
  /// `CET-1CEST,M3.5.0,M10.5.0/3`. A zone without letter abbreviation is named
  /// `STD`/`DST`, see [posixFor].
  final String posix;

  /// tzdata's own string where it differs from [posix]: the bracket form
  /// `<+04>-4`, which only an ESP-IDF 5.x build can read.
  final String? nativePosix;

  /// What to write to a module built with ESP-IDF [idfMajor]; [posix] when unknown.
  /// `<+04>-4` and `STD-4` set the same clock and differ only in the name the module
  /// prints for `%Z` (`time status`, boot log, metric timestamps).
  String posixFor(int? idfMajor) =>
      idfMajor != null && idfMajor >= 5 ? (nativePosix ?? posix) : posix;

  /// ISO 3166-1 alpha-2 country code, empty for `UTC`.
  final String country;

  /// Position among the country's zones in tzdata's `zone.tab`, 0 being the first
  /// (Madrid before Ceuta). The tie-break for a country with several zones on one
  /// rule.
  final int rank;
}}

/// Every canonical zone in tzdata's `zone.tab`, sorted by name.
const List<TimeZoneRegion> timeZoneRegions = [
{rows},
];

/// The entry named [name], or null when the table does not have it, e.g. a region
/// renamed since the table was generated.
TimeZoneRegion? timeZoneRegionNamed(String name) {{
  for (final region in timeZoneRegions) {{
    if (region.name == name) return region;
  }}
  return null;
}}

/// The region that best describes [posix], by exact rule match only: a near-miss
/// would name a city with another clock.
///
/// Among regions sharing the rule, [country] (from the phone's locale) decides,
/// then the lowest [TimeZoneRegion.rank]. Without a matching country the first by
/// name is taken: arbitrary but stable, and the clock is right either way.
TimeZoneRegion? timeZoneRegionForPosix(String posix, {{String? country}}) {{
  TimeZoneRegion? first;
  TimeZoneRegion? inCountry;
  for (final region in timeZoneRegions) {{
    if (region.posix != posix) continue;
    first ??= region;
    if (country == null || region.country != country) continue;
    if (inCountry == null || region.rank < inCountry.rank) inCountry = region;
  }}
  return inCountry ?? first;
}}
''', encoding='utf-8')
    print(f'{OUT}: {len(zones)} zones from tzdata {version}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
