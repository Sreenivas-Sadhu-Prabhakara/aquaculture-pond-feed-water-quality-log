import 'package:aquaculture_pond_log/domain/dates.dart';
import 'package:aquaculture_pond_log/domain/export.dart';
import 'package:aquaculture_pond_log/domain/model.dart';
import 'package:aquaculture_pond_log/domain/names.dart';
import 'package:aquaculture_pond_log/domain/quantity.dart';
import 'package:aquaculture_pond_log/domain/replay.dart';
import 'package:flutter_test/flutter_test.dart';

const pond = Pond(id: 'p1', name: 'Pond 1', registration: 'REG-TEST');
const crop = Crop(
  id: 'c1',
  pondId: 'p1',
  name: 'Crop 1',
  species: 'P. monodon',
  stockingDate: '2027-01-01',
);

LogEntry feed(
  String id,
  int grams, {
  String date = '2027-01-10',
  String rec = '2027-01-10T08:00:00Z',
  String? supersedes,
  String reason = '',
}) => LogEntry(
  id: id,
  cropId: 'c1',
  kind: EntryKind.feed,
  date: date,
  recordedAt: rec,
  feedGrams: grams,
  supersedes: supersedes,
  reason: reason,
);

PondBook bookOf(List<LogEntry> e, {List<String> banned = const []}) => PondBook(
  ponds: const [pond],
  crops: const [crop],
  entries: e,
  bannedList: banned,
);

void main() {
  group('exact quantities', () {
    test('parses decimals into integer units without floats', () {
      expect(parseFixed('12.5', 3), 12500);
      expect(parseFixed('1,250.125', 3), 1250125);
      expect(parseFixed('.5', 2), 50);
      expect(parseFixed('7', 2), 700);
    });

    test('refuses more decimals than kept instead of rounding', () {
      expect(parseFixed('12.3456', 3), isNull);
      expect(parseFixed('7.555', 2), isNull);
    });

    test('refuses junk and negatives', () {
      for (final s in ['', '.', '-1', '1.2.3', 'abc', '1e3']) {
        expect(parseFixed(s, 3), isNull, reason: s);
      }
    });

    test('formats back without trailing zeros', () {
      expect(formatFixed(12500, 3), '12.5');
      expect(formatFixed(5, 3), '0.005');
      expect(formatFixed(700, 2), '7');
    });

    test('0.1 kg added 30 times is exactly 3 kg', () {
      final entries = [
        for (var i = 0; i < 30; i++) feed('f$i', parseFixed('0.1', 3)!),
      ];
      expect(CropTotals.of(entries).feedGrams, 3000);
    });
  });

  group('validation catches typos instead of logging them', () {
    LogEntry water({String time = '05:30', int? doC, int? ph}) => LogEntry(
      id: 'w',
      cropId: 'c1',
      kind: EntryKind.water,
      date: '2027-01-10',
      recordedAt: 'x',
      time: time,
      doCenti: doC,
      phCenti: ph,
    );

    test('pH 75 (for 7.5) is refused', () {
      expect(
        validateEntry(water(ph: 7500), bookOf([]), '2027-01-10'),
        contains(contains('pH must be 0 to 14')),
      );
    });

    test('a water reading needs its time of day', () {
      expect(
        validateEntry(water(time: '', doC: 450), bookOf([]), '2027-01-10'),
        contains(contains('time of the reading')),
      );
      expect(
        validateEntry(water(time: '25:00', doC: 450), bookOf([]), '2027-01-10'),
        isNotEmpty,
      );
      expect(validateEntry(water(doC: 450), bookOf([]), '2027-01-10'), isEmpty);
    });

    test('an empty reading is refused', () {
      expect(
        validateEntry(water(), bookOf([]), '2027-01-10'),
        contains('Enter at least one reading.'),
      );
    });

    test('future dates and dates before stocking are refused', () {
      expect(
        validateEntry(
          feed('f', 100, date: '2027-01-11'),
          bookOf([]),
          '2027-01-10',
        ),
        contains(contains('future')),
      );
      expect(
        validateEntry(
          feed('f', 100, date: '2026-12-31'),
          bookOf([]),
          '2027-01-10',
        ),
        contains(contains('before this crop was stocked')),
      );
    });

    test(
      'a medicine needs its active ingredient; withdrawal may be unknown',
      () {
        const m = LogEntry(
          id: 'm',
          cropId: 'c1',
          kind: EntryKind.medicine,
          date: '2027-01-10',
          recordedAt: 'x',
          name: 'Brand',
          qtyMilli: 500,
          unit: 'kg',
          lastDoseDate: '2027-01-10',
        );
        expect(
          validateEntry(m, bookOf([]), '2027-01-10'),
          contains(contains('active ingredient')),
        );
      },
    );

    test('a course cannot end before it starts or in the future', () {
      const m = LogEntry(
        id: 'm',
        cropId: 'c1',
        kind: EntryKind.medicine,
        date: '2027-01-10',
        recordedAt: 'x',
        name: 'B',
        activeIngredient: 'A',
        qtyMilli: 500,
        unit: 'kg',
        lastDoseDate: '2027-01-09',
        withdrawalDays: 5,
      );
      expect(
        validateEntry(m, bookOf([]), '2027-01-10'),
        contains(contains('before the first dose')),
      );
    });

    test('an unknown <option>-style unit is refused', () {
      const i = LogEntry(
        id: 'i',
        cropId: 'c1',
        kind: EntryKind.input,
        date: '2027-01-10',
        recordedAt: 'x',
        name: 'Lime',
        qtyMilli: 1000,
        unit: '— pick —',
      );
      expect(
        validateEntry(i, bookOf([]), '2027-01-10'),
        contains('Pick a unit.'),
      );
    });
  });

  group('append-only replay', () {
    test('a correction replaces the original in totals; both stay', () {
      final b = bookOf([
        feed('a', 50000),
        feed(
          'b',
          5000,
          supersedes: 'a',
          reason: 'typed 50 for 5',
          rec: '2027-01-11T08:00:00Z',
        ),
      ]);
      expect(b.entries, hasLength(2));
      expect(CropTotals.of(b.entries).feedGrams, 5000);
      expect(statusOf(b.entries.first, b.entries), EntryStatus.corrected);
    });

    test('a correction recorded late gives the same totals in any order', () {
      final entries = [
        feed('a', 10000, date: '2027-01-02'),
        feed('b', 20000, date: '2027-01-03'),
        feed('c', 30000, date: '2027-01-04'),
        // b corrected three weeks later, after more feed was logged
        feed(
          'd',
          25000,
          date: '2027-01-03',
          supersedes: 'b',
          reason: 'scale was off',
          rec: '2027-01-25T08:00:00Z',
        ),
        feed('e', 40000, date: '2027-01-24'),
      ];
      final want = CropTotals.of(entries);
      expect(want.feedGrams, 105000);
      expect(want.feedByDay['2027-01-03'], 25000);
      for (final order in [
        entries.reversed.toList(),
        [entries[3], entries[0], entries[4], entries[1], entries[2]],
      ]) {
        final got = CropTotals.of(order);
        expect(got.feedGrams, want.feedGrams);
        expect(got.feedByDay, want.feedByDay);
      }
    });

    test('a strike-out removes an entry from totals and is marked', () {
      final entries = [
        feed('a', 10000),
        const LogEntry(
          id: 'v',
          cropId: 'c1',
          kind: EntryKind.voided,
          date: '2027-01-10',
          recordedAt: 'y',
          supersedes: 'a',
          reason: 'wrong pond',
        ),
      ];
      expect(CropTotals.of(entries).feedGrams, 0);
      expect(statusOf(entries.first, entries), EntryStatus.struckOut);
    });

    test('an entry already replaced cannot be replaced again', () {
      final b = bookOf([
        feed('a', 1000),
        feed('b', 2000, supersedes: 'a', reason: 'x'),
      ]);
      expect(
        validateEntry(
          feed('c', 3000, supersedes: 'a', reason: 'y'),
          b,
          '2027-01-10',
        ),
        contains(contains('already been corrected')),
      );
      expect(
        validateEntry(
          feed('c', 3000, supersedes: 'b', reason: 'y'),
          b,
          '2027-01-10',
        ),
        isEmpty,
      );
    });

    test('a correction needs a reason and the same kind', () {
      final b = bookOf([feed('a', 1000)]);
      expect(
        validateEntry(feed('c', 3000, supersedes: 'a'), b, '2027-01-10'),
        contains(contains('Say why')),
      );
      const w = LogEntry(
        id: 'w',
        cropId: 'c1',
        kind: EntryKind.water,
        date: '2027-01-10',
        recordedAt: 'x',
        time: '06:00',
        doCenti: 400,
        supersedes: 'a',
        reason: 'r',
      );
      expect(
        validateEntry(w, b, '2027-01-10'),
        contains(contains('same kind')),
      );
    });
  });

  group('names typed two ways', () {
    test('Pond 1, pond-1 and POND1 are one pond', () {
      expect(sameName('Pond 1', 'pond-1'), isTrue);
      expect(sameName('Pond 1', 'POND1'), isTrue);
      expect(sameName('Pond 1', 'Pond 2'), isFalse);
      expect(bookOf([]).pondNamed(' pond-1 ')?.id, 'p1');
    });
  });

  group('storage format', () {
    test('a book round-trips through JSON', () {
      final b = bookOf([feed('a', 1234)], banned: const ['chloramphenicol']);
      final again = PondBook.fromJson(b.toJson());
      expect(again.entries.single.feedGrams, 1234);
      expect(again.bannedList, ['chloramphenicol']);
      expect(again.ponds.single.registration, 'REG-TEST');
    });

    test('a cut-off or foreign document is refused, not read as empty', () {
      expect(
        () => PondBook.fromJson(<String, Object?>{}),
        throwsFormatException,
      );
      expect(
        () => PondBook.fromJson({'format': 1, 'ponds': []}),
        throwsFormatException,
      );
      expect(() => PondBook.fromJson('hello'), throwsFormatException);
    });
  });

  group('export', () {
    test('says it is this tool\'s own layout and lists every entry', () {
      final b = bookOf([
        feed('a', 50000),
        feed('b', 5000, supersedes: 'a', reason: 'typed 50 for 5'),
      ]);
      final text = exportPondHistory(b, pond, '2027-01-12');
      expect(text, contains('NOT a form prescribed'));
      expect(text, contains('replaced by b'));
      expect(text, contains('reason: typed 50 for 5'));
      expect(text, contains('Feed: 5 kg over 1 logged days'));
      expect(text, contains('EMPTY — nothing was checked'));
      expect(text, contains('none recorded in this log'));

      final csv = exportPondCsv(b, pond);
      expect(csv.trim().split('\n'), hasLength(3));
      expect(csv, contains('replaced by b'));
    });

    test('CSV quotes commas and defuses formulas', () {
      expect(csvEscape('a,b'), '"a,b"');
      expect(csvEscape('=SUM(A1)'), "'=SUM(A1)");
      expect(csvEscape('say "hi"'), '"say ""hi"""');
    });
  });

  test('dates refuse impossible days', () {
    expect(isDate('2027-02-29'), isFalse);
    expect(isDate('2028-02-29'), isTrue);
    expect(addDays('2027-12-31', 1), '2028-01-01');
  });
}
