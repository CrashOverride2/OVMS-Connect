/// The timeline: trips, charge sessions and the parked vehicle's climate and
/// 12 V events as one list, newest first.
///
/// The server lists page by number, newest start first, and take no date
/// range, so they are merged page by page down to a *horizon*: nothing older
/// than the oldest row read of a list that still has pages is shown, since
/// that list may yet hold newer rows.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/models/pagination.dart';
import 'package:ovms_connect/core/models/trip_models.dart';
import 'package:ovms_connect/core/models/vehicle_event_models.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Which server list an entry comes from. `name` is persisted (the hidden
/// sources of the timeline's filter), so a value is never renamed.
enum TimelineSource { trips, charges, events }

/// One row of the timeline.
sealed class TimelineEntry {
  const TimelineEntry();

  TimelineSource get source;
  String get id;
  DateTime get startTime;
  DateTime? get endTime;
  double? get startSoc;
  double? get endSoc;

  /// Unique across the lists, whose ids come from different tables.
  String get key => '${source.name}:$id';

  /// Whether a swipe may delete it. Not a charge being recorded: the server
  /// would drop the rest of the session too.
  bool get deletable => true;
}

final class TripTimelineEntry extends TimelineEntry {
  const TripTimelineEntry(this.trip);

  final TripSummary trip;

  @override
  TimelineSource get source => TimelineSource.trips;
  @override
  String get id => trip.id;
  @override
  DateTime get startTime => trip.startTime;
  @override
  DateTime? get endTime => trip.endTime;
  @override
  double? get startSoc => trip.startSoc;
  @override
  double? get endSoc => trip.endSoc;
}

final class ChargeTimelineEntry extends TimelineEntry {
  const ChargeTimelineEntry(this.charge);

  final ChargeSummary charge;

  @override
  TimelineSource get source => TimelineSource.charges;
  @override
  String get id => charge.id;
  @override
  DateTime get startTime => charge.startTime;
  @override
  DateTime? get endTime => charge.endTime;
  @override
  double? get startSoc => charge.startSoc;
  @override
  double? get endSoc => charge.endSoc;
  @override
  bool get deletable => !charge.inProgress;
}

/// Climate or 12 V charging of the parked vehicle. Happens during a stop, so
/// it is never one of the stop's ends ([buildTimelineRows]).
final class EventTimelineEntry extends TimelineEntry {
  const EventTimelineEntry(this.event);

  final VehicleEventSummary event;

  @override
  TimelineSource get source => TimelineSource.events;
  @override
  String get id => event.id;
  @override
  DateTime get startTime => event.startTime;
  @override
  DateTime? get endTime => event.endTime;
  @override
  double? get startSoc => event.startSoc;
  @override
  double? get endSoc => event.endSoc;
  @override
  bool get deletable => !event.inProgress;
}

/// One page of one list, as the server numbered it.
class TimelinePage {
  const TimelinePage(this.rows, this.pagination);

  final List<TimelineEntry> rows;
  final PaginationInfo pagination;
}

typedef TimelineFetch = Future<TimelinePage> Function(int page);

/// One of the lists, as far as it has been read.
class _SourceState {
  _SourceState(this.source, this.fetch, this.pageLimit);

  final TimelineSource source;
  final TimelineFetch fetch;

  /// In the server's order: newest start first.
  final List<TimelineEntry> rows = [];

  int nextPage = 1;
  bool hasMore = true;

  /// The start of the oldest row read since the last full load. A delete does
  /// not move it: the rows that moved up are older still.
  DateTime? oldestRead;

  /// Deletes since the last page was read: later rows moved up by as many, so
  /// the next read starts that much earlier.
  int deletedSincePage = 0;
  int pageLimit;

  /// Why the first page could not be read.
  Object? error;

  /// Advanced by every [reset]. A page read under an older generation writes
  /// nothing, not even its page number.
  int generation = 0;

  /// Whether the list may still hold rows newer than what the others show, so
  /// that it limits the horizon.
  bool get bounds => hasMore && error == null;

  void reset() {
    generation++;
    rows.clear();
    nextPage = 1;
    hasMore = true;
    oldestRead = null;
    deletedSincePage = 0;
    error = null;
  }

  int indexOf(String key) => rows.indexWhere((r) => r.key == key);

  /// Inserts [entry] at the server's position, below rows with the same start
  /// time. A row already there is replaced by the fresh copy.
  void put(TimelineEntry entry) {
    final known = indexOf(entry.key);
    if (known >= 0) {
      rows[known] = entry;
      return;
    }
    if (rows.isEmpty || !entry.startTime.isAfter(rows.last.startTime)) {
      rows.add(entry);
      return;
    }
    final at = rows.indexWhere((r) => r.startTime.isBefore(entry.startTime));
    rows.insert(at < 0 ? rows.length : at, entry);
  }

  void noteRead(Iterable<TimelineEntry> read) {
    for (final r in read) {
      final oldest = oldestRead;
      if (oldest == null || r.startTime.isBefore(oldest)) oldestRead = r.startTime;
    }
  }

  /// Takes the paging of [page], which was asked for as page [requested].
  ///
  /// Counts from [requested], not from the answer's `current_page`: a proxy or
  /// older server may omit it (read as 0) or send a stale one, and the same
  /// page would be read forever.
  void applyPagination(TimelinePage page, int requested) {
    if (page.pagination.limit > 0) pageLimit = page.pagination.limit;
    // An empty page ends the list even if the count promises more.
    hasMore =
        page.rows.isNotEmpty && requested < page.pagination.totalPages;
    nextPage = requested + 1;
  }
}

/// The merged list and the reads that extend it. One per vehicle: the screen
/// disposes it on a switch, and answers still under way are dropped.
class TimelineFeed extends ChangeNotifier {
  /// Without [fetchEvents] the timeline is trips and charges only.
  TimelineFeed({
    required TimelineFetch fetchTrips,
    required TimelineFetch fetchCharges,
    TimelineFetch? fetchEvents,
    this.pageSize = defaultPageSize,
  }) : _sources = List.unmodifiable([
          _SourceState(TimelineSource.trips, fetchTrips, pageSize),
          _SourceState(TimelineSource.charges, fetchCharges, pageSize),
          if (fetchEvents != null)
            _SourceState(TimelineSource.events, fetchEvents, pageSize),
        ]);

  /// Rows per page. Karto's default of five would make every scroll a request.
  static const int defaultPageSize = 20;

  final int pageSize;

  /// In the order that breaks ties between equal start times.
  final List<_SourceState> _sources;

  Iterable<TimelineSource> get sources => _sources.map((s) => s.source);

  /// Advanced by every full load; a read started under an older one writes
  /// nothing.
  int _epoch = 0;
  bool _disposed = false;

  /// True until the first load has answered, so an unloaded feed does not read
  /// as an empty timeline.
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _loadMoreFailed = false;
  Object? _error;
  Future<void>? _loadingMore;
  int _loadingMoreEpoch = -1;

  /// Rows swiped away, left out of every page that arrives (one read before
  /// the delete landed still carries them) unless the delete fails.
  final Set<String> _deleted = {};

  List<TimelineEntry>? _visible;

  /// Whether [visible] must be recomputed.
  bool _visibleDirty = true;

  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;

  /// The last read further failed. Only a scroll or the retry button tries
  /// again, not every frame.
  bool get loadMoreFailed => _loadMoreFailed;

  /// Set when neither the trips nor the charges could be read.
  Object? get error => _error;

  /// Lists whose first page could not be read while another's could.
  Set<TimelineSource> get failedSources => {
        if (_error == null)
          for (final s in _sources)
            if (s.error != null) s.source,
      };

  /// Whether a further read can still add rows.
  bool get hasMore => _sources.any((s) => s.bounds);

  /// The rows of every list down to the horizon, newest start first. The same
  /// list object is returned until its content changes; the screen memoizes on
  /// its identity.
  List<TimelineEntry> get visible {
    final shown = _visible;
    if (shown != null && !_visibleDirty) return shown;
    final fresh = _computeVisible();
    _visibleDirty = false;
    if (shown != null && _sameRows(shown, fresh)) return shown;
    return _visible = fresh;
  }

  static bool _sameRows(List<TimelineEntry> a, List<TimelineEntry> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  List<TimelineEntry> _computeVisible() {
    DateTime? horizon;
    for (final s in _sources) {
      if (!s.bounds) continue;
      final oldest = s.oldestRead;
      // A list not read yet may hold anything.
      if (oldest == null) return const [];
      if (horizon == null || oldest.isAfter(horizon)) horizon = oldest;
    }
    bool shown(TimelineEntry e) =>
        horizon == null || !e.startTime.isBefore(horizon);
    final lists = [
      for (final s in _sources) s.rows.where(shown).toList(),
    ];
    // Merged, not sorted: each list keeps the server's order among equal start
    // times, and between lists a tie goes to the one listed first.
    final heads = List.filled(lists.length, 0);
    final merged = <TimelineEntry>[];
    while (true) {
      var pick = -1;
      for (var k = 0; k < lists.length; k++) {
        if (heads[k] >= lists[k].length) continue;
        if (pick < 0 ||
            lists[k][heads[k]]
                .startTime
                .isAfter(lists[pick][heads[pick]].startTime)) {
          pick = k;
        }
      }
      if (pick < 0) break;
      merged.add(lists[pick][heads[pick]++]);
    }
    return List.unmodifiable(merged);
  }

  void _changed() {
    if (_disposed) return;
    _visibleDirty = true;
    notifyListeners();
  }

  _SourceState? _stateOf(TimelineSource source) {
    for (final s in _sources) {
      if (s.source == source) return s;
    }
    return null;
  }

  /// Reads every list from its first page.
  Future<void> load() async {
    if (_disposed) return;
    final epoch = ++_epoch;
    // A head read under way belongs to the replaced lists: its answers are
    // dropped, and the next one must not join it.
    _refreshingHead = null;
    for (final s in _sources) {
      s.reset();
    }
    _isLoading = true;
    _isLoadingMore = false;
    _loadMoreFailed = false;
    _error = null;
    _changed();

    await Future.wait(_sources.map((s) async {
      try {
        final page = await s.fetch(1);
        if (_disposed || epoch != _epoch) return;
        _applyPage(s, page);
        s.applyPagination(page, 1);
      } catch (e) {
        appLog('Timeline: ${s.source.name} could not be read: $e');
        if (_disposed || epoch != _epoch) return;
        s.error = e;
      }
    }));
    if (_disposed || epoch != _epoch) return;
    _isLoading = false;
    // With both trips and charges unreadable this is the error view, whatever
    // the events answered; otherwise the "only charges" and "only trips" cards
    // would show together.
    final primary =
        _sources.where((s) => s.source != TimelineSource.events).toList();
    if (primary.every((s) => s.error != null)) _error = primary.first.error;
    _changed();
  }

  void _applyPage(_SourceState s, TimelinePage page) {
    for (final row in page.rows) {
      if (row.source != s.source || _deleted.contains(row.key)) continue;
      s.put(row);
    }
    s.noteRead(page.rows);
  }

  /// Reads until at least half a page more is shown or nothing is left, each
  /// step on the list that limits the horizon. A call while one runs joins it.
  Future<void> loadMore() {
    if (_disposed || _isLoading || _error != null || !hasMore) {
      return Future.value();
    }
    final running = _loadingMore;
    if (running != null && _loadingMoreEpoch == _epoch) return running;
    final epoch = _epoch;
    _loadingMoreEpoch = epoch;
    late final Future<void> run;
    run = _loadMore(epoch).whenComplete(() {
      if (identical(_loadingMore, run)) _loadingMore = null;
    });
    _loadingMore = run;
    return run;
  }

  Future<void> _loadMore(int epoch) async {
    final target = visible.length + (pageSize + 1) ~/ 2;
    _isLoadingMore = true;
    _loadMoreFailed = false;
    _changed();
    var failed = false;
    while (!_disposed && epoch == _epoch && visible.length < target) {
      final s = _horizonSource();
      if (s == null) break;
      if (!await _readNextPage(s, epoch)) {
        failed = true;
        break;
      }
    }
    if (_disposed || epoch != _epoch) return;
    _isLoadingMore = false;
    _loadMoreFailed = failed;
    _changed();
  }

  /// The list whose oldest row read is the newest, i.e. the one that limits
  /// the horizon.
  _SourceState? _horizonSource() {
    _SourceState? found;
    for (final s in _sources) {
      if (!s.bounds) continue;
      final oldest = s.oldestRead;
      final best = found?.oldestRead;
      if (found == null ||
          (oldest != null && (best == null || oldest.isAfter(best)))) {
        found = s;
      }
    }
    return found;
  }

  /// Reads the next page of [s]. After deletes it also re-reads the earlier
  /// pages that the moved-up rows slid onto.
  Future<bool> _readNextPage(_SourceState s, int epoch) async {
    final generation = s.generation;
    final page = s.nextPage;
    final shift = s.deletedSincePage;
    final back = shift <= 0 ? 0 : (shift + s.pageLimit - 1) ~/ s.pageLimit;
    final first = page - back < 1 ? 1 : page - back;
    try {
      final results = await Future.wait([
        for (var p = first; p <= page; p++) s.fetch(p),
      ]);
      // The list has started over since (full load or [refreshHead]).
      if (_disposed || epoch != _epoch || generation != s.generation) {
        return true;
      }
      for (final result in results) {
        _applyPage(s, result);
      }
      s.applyPagination(results.last, page);
      s.deletedSincePage =
          s.deletedSincePage > shift ? s.deletedSincePage - shift : 0;
      _changed();
      return true;
    } catch (e) {
      appLog('Timeline: page $page of ${s.source.name} could not be read: $e');
      // A failure of a list that has since started over does not count.
      if (_disposed || epoch != _epoch || generation != s.generation) {
        return true;
      }
      return false;
    }
  }

  /// The most pages [_restart] reads before the list is put in place. Rows
  /// below its horizon then wait for later reads.
  static const int maxRestartPages = 10;

  Future<void>? _refreshingHead;

  /// Reads the first page of every list again and folds in what changed
  /// ([_foldInHead]), keeping the scroll position. A call while one runs joins
  /// it.
  ///
  /// A first page with none of the rows shown means more than a page has
  /// happened: that list is read again ([_restart]). So is one that failed
  /// before; it stays failed if it still cannot be read, so a server without a
  /// charge log does not cost the trips their position. Only when no list was
  /// readable and nothing is shown is it a full load.
  Future<void> refreshHead() {
    if (_disposed || _isLoading) return Future.value();
    if (_error != null) return load();
    final running = _refreshingHead;
    if (running != null) return running;
    late final Future<void> run;
    run = _refreshHead().whenComplete(() {
      if (identical(_refreshingHead, run)) _refreshingHead = null;
    });
    _refreshingHead = run;
    return run;
  }

  Future<void> _refreshHead() async {
    final epoch = _epoch;
    final generations = [for (final s in _sources) s.generation];
    final pages = await Future.wait(_sources.map((s) async {
      try {
        return await s.fetch(1);
      } catch (e) {
        appLog('Timeline: ${s.source.name} could not be read again: $e');
        return null;
      }
    }));
    if (_disposed || epoch != _epoch) return;
    bool current(int i) =>
        pages[i] != null && generations[i] == _sources[i].generation;
    bool startsOver(_SourceState s) => s.error != null || s.rows.isEmpty;

    var changed = false;
    for (var i = 0; i < _sources.length; i++) {
      final s = _sources[i];
      if (!current(i) || startsOver(s)) continue;
      final page = pages[i]!;
      final overlaps = page.rows
          .any((r) => s.indexOf(r.key) >= 0 || _deleted.contains(r.key));
      // An empty first page is a list with nothing left, which the fold-in
      // clears. Only a non-empty page without a shown row means more happened
      // than a page holds.
      if (!overlaps &&
          (page.rows.isNotEmpty || page.pagination.totalPages > 1)) {
        return load();
      }
      _foldInHead(s, page);
      changed = true;
    }
    if (changed) _changed();

    // After the fold-in: a restarted list must reach back to what is shown now.
    for (var i = 0; i < _sources.length; i++) {
      final s = _sources[i];
      if (!current(i) || !startsOver(s)) continue;
      // Read, empty and still empty: a restart would advance its generation
      // and rebuild the screen on every return to the app.
      if (s.error == null &&
          !s.hasMore &&
          s.rows.isEmpty &&
          pages[i]!.rows.isEmpty) {
        continue;
      }
      if (await _restart(s, pages[i]!, epoch)) _changed();
      if (_disposed || epoch != _epoch) return;
    }
  }

  /// Folds the fresh first [page] into [s]. A shown row the page should hold
  /// (started after its oldest, or any row if the page is the whole list) but
  /// does not is gone from the server, e.g. a charge discarded as too short.
  /// It is removed and counted as a delete, since later rows moved up.
  void _foldInHead(_SourceState s, TimelinePage page) {
    final fresh = {for (final r in page.rows) r.key};
    DateTime? floor;
    for (final r in page.rows) {
      final f = floor;
      if (f == null || r.startTime.isBefore(f)) floor = r.startTime;
    }
    // The whole list: the page says it is the only one, or it is short and
    // does not say.
    final whole = page.pagination.totalPages == 1 ||
        (page.rows.length < s.pageLimit && page.pagination.totalPages <= 1);
    final before = s.rows.length;
    s.rows.removeWhere((r) =>
        !fresh.contains(r.key) &&
        (whole || (floor != null && r.startTime.isAfter(floor))));
    s.deletedSincePage += before - s.rows.length;
    _applyPage(s, page);
  }

  /// Starts [s] over from its [first] page: a list that failed before, or one
  /// whose shown rows are all gone. Returns whether it was put in place.
  ///
  /// Page 1 alone would raise the horizon and remove the older rows a reader
  /// has scrolled to, so it reads on, up to [maxRestartPages], until it reaches
  /// as far back as what is shown, and only then replaces the list. If a page
  /// fails, the list stays as it was.
  Future<bool> _restart(
      _SourceState s, TimelinePage first, int epoch) async {
    final generation = s.generation;
    bool stale() => _disposed || epoch != _epoch || generation != s.generation;
    final pages = [first];
    var requested = 1;
    while (pages.length < maxRestartPages) {
      final last = pages.last;
      if (last.rows.isEmpty || requested >= last.pagination.totalPages) break;
      final shown = visible;
      DateTime? reached;
      for (final page in pages) {
        for (final r in page.rows) {
          final at = reached;
          if (at == null || r.startTime.isBefore(at)) reached = r.startTime;
        }
      }
      if (shown.isEmpty ||
          reached == null ||
          !reached.isAfter(shown.last.startTime)) {
        break;
      }
      try {
        final next = await s.fetch(requested + 1);
        if (stale()) return false;
        pages.add(next);
        requested++;
      } catch (e) {
        appLog('Timeline: page ${requested + 1} of ${s.source.name} could '
            'not be read again: $e');
        return false;
      }
    }
    if (stale()) return false;
    // Also drops any later page of the list still under way.
    s.reset();
    for (final page in pages) {
      _applyPage(s, page);
    }
    s.applyPagination(pages.last, requested);
    return true;
  }

  /// Takes [entry] off the list, and out of arriving pages, while its delete
  /// is under way.
  void markDeleting(TimelineEntry entry) {
    if (_disposed) return;
    _deleted.add(entry.key);
    final s = _stateOf(entry.source);
    if (s == null) return;
    final at = s.indexOf(entry.key);
    if (at >= 0) s.rows.removeAt(at);
    _changed();
  }

  /// The server deleted [entry]: every later row of its list moved up.
  void deleteSucceeded(TimelineEntry entry) {
    if (_disposed) return;
    _stateOf(entry.source)?.deletedSincePage++;
  }

  /// The delete of [entry] failed: it is put back, but only within what has
  /// been read of its list; past that it comes with its page.
  void deleteFailed(TimelineEntry entry) {
    if (_disposed) return;
    _deleted.remove(entry.key);
    final s = _stateOf(entry.source);
    if (s == null || s.indexOf(entry.key) >= 0) return;
    final oldest = s.oldestRead;
    final inWindow = s.error == null &&
        oldest != null &&
        (!s.hasMore || !entry.startTime.isBefore(oldest));
    if (!inWindow) return;
    s.put(entry);
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The shortest stop between two entries that gets a gap row.
const Duration kTimelineMinGap = Duration(minutes: 10);

/// One line of the timeline as drawn.
sealed class TimelineRow {
  const TimelineRow();
}

/// The start of a day, in local time, above its first entry.
final class TimelineDayHeader extends TimelineRow {
  const TimelineDayHeader(this.day);

  /// Midnight of the day, local.
  final DateTime day;
}

/// The trip under way, above everything else.
final class TimelineRunningTripRow extends TimelineRow {
  const TimelineRunningTripRow(this.trip);

  final CurrentTrip trip;
}

final class TimelineEntryRow extends TimelineRow {
  const TimelineEntryRow(this.entry);

  final TimelineEntry entry;
}

/// The time the car stood between two entries and the change of SoC meanwhile
/// (self-discharge or an unrecorded charge).
final class TimelineGapRow extends TimelineRow {
  const TimelineGapRow(this.parked, this.socDelta);

  final Duration parked;

  /// The newer entry's start SoC minus the older one's end SoC; null unless
  /// both are known.
  final double? socDelta;
}

/// The rows to draw for [entries] (newest first, as in [TimelineFeed.visible]),
/// with the trip under way on top.
///
/// A gap row of at least [minGap] goes above the older entry's day header,
/// since the stop began on the newer day's side of it. An
/// [EventTimelineEntry] is no end of a stop: it goes below the gap row that is
/// measured between the trips and charges around it.
List<TimelineRow> buildTimelineRows(
  List<TimelineEntry> entries, {
  CurrentTrip? running,
  Duration minGap = kTimelineMinGap,
}) {
  final rows = <TimelineRow>[];
  DateTime? day;
  ({DateTime start, double? startSoc})? newer;

  void add(DateTime start, double? startSoc, TimelineRow row) {
    final local = start.toLocal();
    final thisDay = DateTime(local.year, local.month, local.day);
    if (day != thisDay) {
      rows.add(TimelineDayHeader(thisDay));
      day = thisDay;
    }
    rows.add(row);
    newer = (start: start, startSoc: startSoc);
  }

  TimelineGapRow? gapBelow(DateTime? olderEnd, double? olderEndSoc) {
    final n = newer;
    if (n == null || olderEnd == null) return null;
    final parked = n.start.difference(olderEnd);
    if (parked < minGap) return null;
    final delta = n.startSoc != null && olderEndSoc != null
        ? n.startSoc! - olderEndSoc
        : null;
    return TimelineGapRow(parked, delta);
  }

  // Skipped if already listed: the two reads may straddle the trip's end.
  if (running != null &&
      !entries.any((e) => e is TripTimelineEntry && e.id == running.id)) {
    add(running.startTime, running.startSoc, TimelineRunningTripRow(running));
  }
  // Events since the last trip or charge, newest first, waiting for the entry
  // that ends their stop.
  final during = <TimelineEntry>[];
  void addDuring() {
    final keep = newer;
    for (final event in during) {
      add(event.startTime, event.startSoc, TimelineEntryRow(event));
    }
    during.clear();
    newer = keep;
  }

  for (final entry in entries) {
    if (entry is EventTimelineEntry) {
      during.add(entry);
      continue;
    }
    final gap = gapBelow(entry.endTime, entry.endSoc);
    if (gap != null) rows.add(gap);
    addDuring();
    add(entry.startTime, entry.startSoc, TimelineEntryRow(entry));
  }
  addDuring();
  return rows;
}
