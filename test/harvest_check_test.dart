import 'package:aquaculture_pond_log/domain/harvest_check.dart';
import 'package:aquaculture_pond_log/domain/model.dart';
import 'package:aquaculture_pond_log/ui/common.dart';
import 'package:aquaculture_pond_log/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';

const crop = Crop(
  id: 'c1',
  pondId: 'p1',
  name: 'Crop 1',
  species: 'L. vannamei',
  stockingDate: '2027-01-01',
);

LogEntry med(
  String id, {
  String date = '2027-02-01',
  String last = '',
  int? days = 7,
  String name = 'Product X',
  String ingredient = 'oxytetracycline',
  List<String> bannedAtEntry = const [],
  String? supersedes,
  String reason = '',
}) => LogEntry(
  id: id,
  cropId: 'c1',
  kind: EntryKind.medicine,
  date: date,
  recordedAt: '2027-02-01T10:00:00Z',
  name: name,
  activeIngredient: ingredient,
  qtyMilli: 1000,
  unit: 'kg',
  lastDoseDate: last,
  withdrawalDays: days,
  bannedAtEntry: bannedAtEntry,
  supersedes: supersedes,
  reason: reason,
);

HarvestCheck check(
  List<LogEntry> entries, {
  String? harvest,
  List<String> banned = const ['chloramphenicol'],
  String today = '2027-02-05',
}) => HarvestCheck.of(
  crop.withPlannedHarvest(harvest),
  PondBook(
    crops: [crop.withPlannedHarvest(harvest)],
    entries: entries,
    bannedList: banned,
  ),
  today,
);

void main() {
  group('withdrawal clock', () {
    test('first clear day is last dose + N + 1 (dose day never counts)', () {
      // 7 days after a dose on 1 Feb: 2..8 Feb are the 7 full days.
      expect(WithdrawalClock(med('a')).clearFrom, '2027-02-09');
      expect(WithdrawalClock(med('a', days: 0)).clearFrom, '2027-02-02');
      expect(WithdrawalClock(med('a', days: 30)).clearFrom, '2027-03-04');
    });

    test('runs from the LAST dose of a course, not the first', () {
      final c = WithdrawalClock(med('a', last: '2027-02-05'));
      expect(c.clearFrom, '2027-02-13');
    });

    test('the boundary day: the day before clear-from is inside', () {
      final c = WithdrawalClock(med('a'));
      expect(c.covers('2027-02-08'), isTrue);
      expect(c.covers('2027-02-09'), isFalse);
      expect(c.covers('2027-02-01'), isTrue);
    });

    test('crosses a month and a leap day correctly', () {
      final c = WithdrawalClock(med('a', date: '2028-02-25', days: 5));
      expect(c.clearFrom, '2028-03-02');
    });

    test('an unknown period is not a "no"', () {
      final c = WithdrawalClock(med('a', days: null));
      expect(c.clearFrom, isNull);
      expect(c.covers('2099-01-01'), isNull);
    });
  });

  group('planned-harvest check', () {
    test('a harvest inside a withdrawal period is blocked and named', () {
      final h = check([med('a')], harvest: '2027-02-08');
      expect(h.findings, contains(Finding.insideWithdrawal));
      expect(h.blocking, isTrue);
      expect(h.headline, startsWith('DO NOT HARVEST on 2027-02-08'));
      expect(h.details().first, contains('clear from 2027-02-09'));
    });

    test('the latest of several courses decides', () {
      final h = check([
        med('a', days: 3),
        med('b', date: '2027-02-03', days: 10, name: 'Y'),
      ], harvest: '2027-02-10');
      expect(h.covering.map((c) => c.entry.id), ['b']);
      expect(h.earliestClearHarvest, '2027-02-14');
    });

    test('a missing withdrawal period blocks a clear verdict', () {
      final h = check([
        med('a', days: 7),
        med('b', days: null),
      ], harvest: '2099-01-01');
      expect(h.findings, contains(Finding.withdrawalUnknown));
      expect(h.findings, isNot(contains(Finding.clearOfRecorded)));
      expect(h.blocking, isTrue);
      expect(h.earliestClearHarvest, isNull);
      expect(h.headline, contains('Cannot check'));
    });

    test('no medicine logged is never worded as residue-free', () {
      final h = check([], harvest: '2027-03-01');
      expect(h.findings, contains(Finding.noMedicineRecorded));
      expect(h.findings, isNot(contains(Finding.clearOfRecorded)));
      expect(h.headline, 'No medicine recorded in this log');
      expect(h.details().join(' '), contains('it is not a residue test'));
    });

    test('a clear verdict still says it is not a residue test', () {
      final h = check([med('a')], harvest: '2027-02-09');
      expect(h.findings, contains(Finding.clearOfRecorded));
      expect(h.blocking, isFalse);
      expect(h.details().join(' '), contains('not a residue test'));
      expect(h.details().join(' '), contains('MRL'));
    });

    test('no plan: says so and offers the earliest clear day', () {
      final h = check([med('a')]);
      expect(h.findings, contains(Finding.noPlan));
      expect(h.details().join(' '), contains('2027-02-09'));
    });

    test('a plan in the past is pointed out', () {
      final h = check([], harvest: '2027-02-01', today: '2027-02-05');
      expect(h.findings, contains(Finding.planInPast));
    });

    test('a corrected course is judged on the correction only', () {
      final h = check([
        med('a', days: 30),
        med('b', days: 5, supersedes: 'a', reason: 'typed 30 for 5'),
      ], harvest: '2027-02-10');
      expect(h.clocks.map((c) => c.entry.id), ['b']);
      expect(h.findings, contains(Finding.clearOfRecorded));
    });
  });

  group('banned list', () {
    test('matches ignoring case, spaces and punctuation, inside salts', () {
      expect(
        bannedMatches('Vetmed', 'Chloramphenicol sodium succinate', [
          'chloramphenicol',
        ]),
        ['chloramphenicol'],
      );
      expect(bannedMatches('X', 'Chlor-amphenicol', ['CHLORAMPHENICOL']), [
        'CHLORAMPHENICOL',
      ]);
      expect(
        bannedMatches('X', 'oxytetracycline', ['chloramphenicol']),
        isEmpty,
      );
    });

    test('a near-miss spelling is shown as a look-alike', () {
      expect(bannedLookAlikes('X', 'chloramfenicol', ['chloramphenicol']), [
        'chloramphenicol',
      ]);
    });

    test('a banned substance is flagged even with its withdrawal done', () {
      final h = check([
        med('a', ingredient: 'chloramphenicol'),
      ], harvest: '2027-06-01');
      expect(h.findings, contains(Finding.bannedRecorded));
      expect(h.findings, contains(Finding.clearOfRecorded));
      expect(h.blocking, isTrue);
      expect(h.headline, contains('banned list'));
    });

    test('removing a name from the list later does not clear a past use', () {
      final h = check(
        [
          med(
            'a',
            ingredient: 'chloramphenicol',
            bannedAtEntry: const ['chloramphenicol'],
          ),
        ],
        harvest: '2027-06-01',
        banned: const ['nitrofurazone'],
      );
      expect(h.findings, contains(Finding.bannedRecorded));
      expect(h.details().join(' '), contains('since been removed'));
    });

    test('an empty banned list is reported as not checked', () {
      final h = check([
        med('a', ingredient: 'chloramphenicol'),
      ], banned: const []);
      expect(h.findings, contains(Finding.bannedListEmpty));
      expect(h.findings, isNot(contains(Finding.bannedRecorded)));
      expect(h.details().join(' '), contains('nothing was checked'));
    });

    test('a near-miss of a banned name never reads as clear', () {
      final h = check([
        med('a', name: 'Chloramfenicol 20', ingredient: 'chloramfenicol'),
      ], harvest: '2027-06-01');
      expect(h.findings, contains(Finding.bannedLookAlike));
      expect(h.headline, startsWith('Check first'));
      expect(h.headline, isNot(contains('after every recorded')));
      expect(toneOf(h), Tone.warn);
    });
  });
}
