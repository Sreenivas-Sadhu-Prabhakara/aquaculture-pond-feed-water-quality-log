/// Reading the append-only log: which entries still count, and the totals
/// they add up to. Everything here is worked out from the entries each time;
/// nothing is a stored running total.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'model.dart';

/// Ids that a later entry corrects or strikes out.
Set<String> supersededIds(Iterable<LogEntry> entries) => {
  for (final e in entries)
    if (e.supersedes != null) e.supersedes!,
};

/// The entries that still count: not struck out, not replaced by a
/// correction, and not themselves strike-outs.
///
/// Worked out as a set, so the answer does not depend on the order the
/// entries are stored or were recorded in — a correction typed in a week
/// late gives the same totals as one typed straight away.
List<LogEntry> effectiveEntries(Iterable<LogEntry> entries) {
  final gone = supersededIds(entries);
  final list =
      entries
          .where((e) => e.kind != EntryKind.voided && !gone.contains(e.id))
          .toList()
        ..sort(byEventThenRecorded);
  return list;
}

/// Oldest event first; entries on the same day in the order they were
/// written.
int byEventThenRecorded(LogEntry a, LogEntry b) {
  final d = a.date.compareTo(b.date);
  if (d != 0) return d;
  final r = a.recordedAt.compareTo(b.recordedAt);
  return r != 0 ? r : a.id.compareTo(b.id);
}

/// What became of one entry, for showing the full history.
enum EntryStatus { counts, corrected, struckOut, strikeOut }

EntryStatus statusOf(LogEntry e, Iterable<LogEntry> all) {
  if (e.kind == EntryKind.voided) return EntryStatus.strikeOut;
  for (final x in all) {
    if (x.supersedes == e.id) {
      return x.kind == EntryKind.voided
          ? EntryStatus.struckOut
          : EntryStatus.corrected;
    }
  }
  return EntryStatus.counts;
}

/// The entry that replaced or struck out [e], if any.
LogEntry? replacementOf(LogEntry e, Iterable<LogEntry> all) {
  for (final x in all) {
    if (x.supersedes == e.id) return x;
  }
  return null;
}

/// The crop's running figures, from its effective entries.
class CropTotals {
  const CropTotals({
    required this.feedGrams,
    required this.feedDays,
    required this.feedByDay,
    required this.waterReadings,
    required this.lowestDo,
    required this.exchanges,
    required this.inputs,
    required this.medicines,
  });

  /// Feed given over the crop, grams.
  final int feedGrams;

  /// Distinct days on which feed was logged.
  final int feedDays;
  final Map<String, int> feedByDay;
  final List<LogEntry> waterReadings;

  /// The lowest dissolved-oxygen reading logged, with its entry (for the
  /// date and time), or `null` if none was logged.
  final LogEntry? lowestDo;
  final List<LogEntry> exchanges;
  final List<LogEntry> inputs;
  final List<LogEntry> medicines;

  static CropTotals of(Iterable<LogEntry> cropEntries) {
    final live = effectiveEntries(cropEntries);
    final byDay = <String, int>{};
    var total = 0;
    LogEntry? low;
    for (final e in live) {
      if (e.kind == EntryKind.feed && e.feedGrams != null) {
        total += e.feedGrams!;
        byDay[e.date] = (byDay[e.date] ?? 0) + e.feedGrams!;
      }
      if (e.kind == EntryKind.water && e.doCenti != null) {
        if (low == null || e.doCenti! < low.doCenti!) low = e;
      }
    }
    List<LogEntry> of(EntryKind k) => live.where((e) => e.kind == k).toList();
    return CropTotals(
      feedGrams: total,
      feedDays: byDay.length,
      feedByDay: byDay,
      waterReadings: of(EntryKind.water),
      lowestDo: low,
      exchanges: of(EntryKind.exchange),
      inputs: of(EntryKind.input),
      medicines: of(EntryKind.medicine),
    );
  }
}
