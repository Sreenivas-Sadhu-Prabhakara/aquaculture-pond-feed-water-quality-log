/// The withdrawal clock and the planned-harvest check.
///
/// The tool holds NO drug data: no withdrawal periods, no residue limits, no
/// banned list of its own. Every withdrawal period is the number of days the
/// farmer typed from the product label or the vet's instruction, and the
/// banned list is the one the farmer typed in from the official list they
/// were given. What this file owns is the arithmetic and the wording, and the
/// rule that a gap in the data is never reported as "clear".
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'model.dart';
import 'names.dart';
import 'replay.dart';

/// How the clock counts, stated once so the screen, the export and the
/// tests all say the same thing.
const String clockRule =
    'Counted from the LAST dose day of each course. The dose day itself does '
    'not count, so a withdrawal period of N days ends after N full days and '
    'the first clear day is the day after that (last dose + N + 1). This is '
    'deliberately one day stricter than counting from the dose hour. The '
    'number of days is what you entered from the label or your vet; this '
    'app holds no drug data.';

/// One medicine course's withdrawal clock.
class WithdrawalClock {
  const WithdrawalClock(this.entry);

  final LogEntry entry;

  bool get known => entry.withdrawalDays != null;

  /// The first day a harvest falls outside this course's withdrawal period,
  /// or `null` when the period was not entered.
  String? get clearFrom =>
      known ? addDays(entry.courseEnd, entry.withdrawalDays! + 1) : null;

  /// Whether a harvest on [date] would fall inside the withdrawal period.
  /// `null` when the period is not known: that is not a "no".
  bool? covers(String date) {
    final c = clearFrom;
    if (c == null) return null;
    return date.compareTo(c) < 0;
  }

  /// Whole days from [today] until [clearFrom]; 0 or less once clear.
  int? daysLeft(String today) {
    final c = clearFrom;
    return c == null ? null : daysBetween(today, c);
  }
}

/// A medicine entry whose product or active ingredient matches the banned
/// list, now or when it was saved.
class BannedHit {
  const BannedHit({
    required this.entry,
    required this.matchesNow,
    required this.lookAlikes,
  });

  final LogEntry entry;

  /// Banned-list entries matched by the current list.
  final List<String> matchesNow;

  /// Banned-list entries matched when the entry was saved.
  List<String> get matchesAtEntry => entry.bannedAtEntry;

  /// Banned-list entries that are spelt within two letters of a word on the
  /// label: maybe the same substance mistyped, so shown, never ignored.
  final List<String> lookAlikes;

  bool get isBanned => matchesNow.isNotEmpty || matchesAtEntry.isNotEmpty;
}

/// Banned-list entries that the product name or active ingredient contains,
/// ignoring case, spaces and punctuation ("Chloramphenicol" matches
/// "chloramphenicol sodium succinate").
List<String> bannedMatches(
  String product,
  String ingredient,
  List<String> banned,
) {
  final hay = <String>[normalizeName(product), normalizeName(ingredient)];
  return <String>[
    for (final b in banned)
      if (normalizeName(b).length >= 3 &&
          hay.any((h) => h.contains(normalizeName(b))))
        b,
  ];
}

/// Banned-list entries that are a near-miss spelling of a word on the
/// label, and not already an exact match.
List<String> bannedLookAlikes(
  String product,
  String ingredient,
  List<String> banned,
) {
  final exact = bannedMatches(product, ingredient, banned).toSet();
  final words = '$product $ingredient'
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .map(normalizeName)
      .where((w) => w.length >= 5)
      .toList();
  return <String>[
    for (final b in banned)
      if (!exact.contains(b) &&
          normalizeName(b).length >= 5 &&
          words.any((w) => editDistance(w, normalizeName(b)) <= 2))
        b,
  ];
}

enum Finding {
  /// The planned harvest falls inside at least one withdrawal period.
  insideWithdrawal,

  /// At least one course has no withdrawal period entered.
  withdrawalUnknown,

  /// A substance on the banned list was recorded.
  bannedRecorded,

  /// A product's name is a near-miss of a banned-list entry.
  bannedLookAlike,

  /// The banned list is empty, so nothing was checked against it.
  bannedListEmpty,

  /// No planned harvest date is set.
  noPlan,

  /// The planned harvest date has already passed.
  planInPast,

  /// No medicine is recorded for this crop.
  noMedicineRecorded,

  /// The planned harvest is after every recorded withdrawal period.
  clearOfRecorded,
}

/// The planned-harvest check for one crop.
class HarvestCheck {
  HarvestCheck._(
    this.harvestDate,
    this.clocks,
    this.banned,
    this.findings,
    this.bannedListEmpty,
  );

  /// Builds the check from the crop's log. [today] is the phone's date now.
  factory HarvestCheck.of(Crop crop, PondBook book, String today) {
    final live = effectiveEntries(book.entriesOf(crop.id));
    final meds = live.where((e) => e.kind == EntryKind.medicine).toList();
    final clocks = meds.map(WithdrawalClock.new).toList();
    final hits = <BannedHit>[];
    for (final m in meds) {
      final hit = BannedHit(
        entry: m,
        matchesNow: bannedMatches(m.name, m.activeIngredient, book.bannedList),
        lookAlikes: bannedLookAlikes(
          m.name,
          m.activeIngredient,
          book.bannedList,
        ),
      );
      if (hit.isBanned || hit.lookAlikes.isNotEmpty) hits.add(hit);
    }
    final plan = crop.plannedHarvest;
    final f = <Finding>[];
    if (plan != null && clocks.any((c) => c.covers(plan) == true)) {
      f.add(Finding.insideWithdrawal);
    }
    if (clocks.any((c) => !c.known)) f.add(Finding.withdrawalUnknown);
    if (hits.any((h) => h.isBanned)) f.add(Finding.bannedRecorded);
    if (hits.any((h) => h.lookAlikes.isNotEmpty)) {
      f.add(Finding.bannedLookAlike);
    }
    if (book.bannedList.isEmpty) f.add(Finding.bannedListEmpty);
    if (plan == null) f.add(Finding.noPlan);
    if (plan != null && plan.compareTo(today) < 0) f.add(Finding.planInPast);
    if (meds.isEmpty) f.add(Finding.noMedicineRecorded);
    if (plan != null &&
        meds.isNotEmpty &&
        !f.contains(Finding.insideWithdrawal) &&
        !f.contains(Finding.withdrawalUnknown)) {
      f.add(Finding.clearOfRecorded);
    }
    return HarvestCheck._(plan, clocks, hits, f, book.bannedList.isEmpty);
  }

  final String? harvestDate;
  final List<WithdrawalClock> clocks;
  final List<BannedHit> banned;
  final List<Finding> findings;
  final bool bannedListEmpty;

  /// Whether the check found something the farmer must act on before a
  /// harvest. A "clear" headline is only possible when this is false.
  bool get blocking =>
      findings.contains(Finding.insideWithdrawal) ||
      findings.contains(Finding.withdrawalUnknown) ||
      findings.contains(Finding.bannedRecorded);

  /// The latest clear-from day across all courses, or `null` when there are
  /// no courses or any course's period is unknown (then nobody can say).
  String? get earliestClearHarvest {
    if (clocks.isEmpty || clocks.any((c) => !c.known)) return null;
    return clocks
        .map((c) => c.clearFrom!)
        .reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
  }

  /// The courses whose withdrawal period covers the planned harvest.
  List<WithdrawalClock> get covering {
    final p = harvestDate;
    if (p == null) return const <WithdrawalClock>[];
    return clocks.where((c) => c.covers(p) == true).toList();
  }

  /// One-line headline, worst finding first.
  String get headline {
    if (findings.contains(Finding.insideWithdrawal)) {
      return 'DO NOT HARVEST on $harvestDate: inside a withdrawal period';
    }
    if (findings.contains(Finding.bannedRecorded)) {
      return 'A substance on your banned list is recorded for this crop';
    }
    if (findings.contains(Finding.withdrawalUnknown)) {
      return 'Cannot check: a withdrawal period was not entered';
    }
    // A near-miss of a banned name is most likely that substance mistyped:
    // it must never sit under a "clear" headline.
    if (findings.contains(Finding.bannedLookAlike)) {
      return 'Check first: a medicine is spelt like a substance on your '
          'banned list';
    }
    if (findings.contains(Finding.noPlan)) {
      return 'No planned harvest date set';
    }
    if (findings.contains(Finding.noMedicineRecorded)) {
      return 'No medicine recorded in this log';
    }
    return 'Planned harvest $harvestDate is after every recorded '
        'withdrawal period';
  }

  /// Every finding as a sentence, worst first.
  List<String> details() {
    final out = <String>[];
    for (final c in covering) {
      out.add(
        '${c.entry.name} (${c.entry.activeIngredient}), last dose '
        '${c.entry.courseEnd}, withdrawal ${plural(c.entry.withdrawalDays!, 'day')}'
        ': clear from ${c.clearFrom}.',
      );
    }
    for (final h in banned.where((h) => h.isBanned)) {
      final names = {...h.matchesNow, ...h.matchesAtEntry}.join(', ');
      out.add(
        '${h.entry.name} (${h.entry.activeIngredient}) on '
        '${h.entry.date} matches your banned list: $names. A withdrawal '
        'period does not make a banned substance acceptable.',
      );
      final dropped = h.matchesAtEntry
          .where((n) => !h.matchesNow.contains(n))
          .toList();
      if (dropped.isNotEmpty) {
        out.add(
          'Note: ${dropped.join(', ')} was on the banned list when '
          'this entry was saved and has since been removed from it.',
        );
      }
    }
    for (final c in clocks.where((c) => !c.known)) {
      out.add(
        '${c.entry.name} (${c.entry.activeIngredient}), last dose '
        '${c.entry.courseEnd}: withdrawal period not entered. Until it is, '
        'this app cannot say when a harvest is clear. Ask your vet or read '
        'the label, then correct the entry.',
      );
    }
    for (final h in banned.where((h) => h.lookAlikes.isNotEmpty)) {
      out.add(
        '${h.entry.name} (${h.entry.activeIngredient}) is spelt '
        'close to ${h.lookAlikes.join(', ')} on your banned list. Check '
        'whether it is the same substance.',
      );
    }
    if (findings.contains(Finding.planInPast)) {
      out.add(
        'The planned harvest date $harvestDate has already passed. '
        'Set the new date.',
      );
    }
    if (findings.contains(Finding.noPlan)) {
      final e = earliestClearHarvest;
      out.add(
        e == null
            ? 'Set a planned harvest date to check it against the log.'
            : 'Set a planned harvest date to check it. On what is logged, the '
                  'earliest day outside every withdrawal period is $e.',
      );
    }
    if (findings.contains(Finding.noMedicineRecorded)) {
      out.add(
        'No medicine or antibiotic is recorded for this crop. That is '
        'only what was written here: it is not a residue test, and it '
        'does not show the crop is free of residues.',
      );
    }
    if (findings.contains(Finding.clearOfRecorded)) {
      out.add(
        'Latest recorded clear-from day: $earliestClearHarvest. This '
        'covers only the medicines in this log. It is not a residue test '
        'and does not show the harvest meets any residue limit (MRL); the '
        'processor or a lab tests for that.',
      );
    }
    if (bannedListEmpty) {
      out.add(
        'Your banned-substance list is empty, so nothing was checked '
        'against it. Add the list you were given in Settings.',
      );
    }
    return out;
  }
}
