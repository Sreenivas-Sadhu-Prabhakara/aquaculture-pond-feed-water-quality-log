import 'package:aquaculture_pond_log/data/pond_repository.dart';
import 'package:aquaculture_pond_log/data/pond_store.dart';
import 'package:aquaculture_pond_log/domain/harvest_check.dart';
import 'package:aquaculture_pond_log/domain/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A repository whose writes can be made to fail.
class FlakyRepository extends PondRepository {
  FlakyRepository(super.prefs);
  bool fail = false;
  @override
  Future<bool> save(PondBook book) async => fail ? false : super.save(book);
}

DateTime clock() => DateTime(2027, 2, 10, 9, 30);

Future<PondStore> storeWith(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return PondStore(
    PondRepository(await SharedPreferences.getInstance()),
    clock: clock,
  );
}

Future<String> cropIn(PondStore s) async {
  expect(await s.addPond('Pond 1'), isNull);
  expect(
    await s.addCrop(
      pondId: s.book.ponds.single.id,
      name: 'Crop 1',
      species: 'L. vannamei',
      stockingDate: '2027-01-15',
    ),
    isNull,
  );
  return s.book.crops.single.id;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a damaged stored log is refused, kept, and blocks every write',
    () async {
      final s = await storeWith({PondRepository.storageKey: '{"format":1,"po'});
      expect(s.damagedData, '{"format":1,"po');
      expect(s.book.ponds, isEmpty);
      expect(await s.addPond('Pond 1'), contains('damaged'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(PondRepository.storageKey), '{"format":1,"po');
    },
  );

  test('an empty stored string is damaged, not a fresh log', () async {
    final s = await storeWith({PondRepository.storageKey: ''});
    expect(s.damagedData, isNotNull);
  });

  test('a failed write leaves memory as it was and says so', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = FlakyRepository(await SharedPreferences.getInstance());
    final s = PondStore(repo, clock: clock);
    repo.fail = true;
    expect(await s.addPond('Pond 1'), contains('would not store'));
    expect(s.book.ponds, isEmpty);
    expect(s.saveError, isNotNull);
  });

  test('a pond name typed another way is refused', () async {
    final s = await storeWith({});
    await s.addPond('Pond 1');
    expect(await s.addPond('pond-1'), contains('already in the log'));
    expect(s.book.ponds, hasLength(1));
  });

  test('an entry with no date takes today at the moment of saving', () async {
    final s = await storeWith({});
    final c = await cropIn(s);
    final p = await s.addEntry(
      LogEntry(
        id: '',
        cropId: c,
        kind: EntryKind.feed,
        date: '',
        recordedAt: '',
        feedGrams: 12500,
      ),
    );
    expect(p, isEmpty);
    final e = s.book.entries.single;
    expect(e.date, '2027-02-10');
    expect(e.recordedAt, startsWith('2027-02-10'));
  });

  test('a medicine stores the banned-list match of the moment', () async {
    final s = await storeWith({});
    final c = await cropIn(s);
    await s.setBannedList(['Chloramphenicol', ' chloramphenicol ', ''], 'test');
    expect(s.book.bannedList, ['Chloramphenicol']);
    expect(
      await s.addEntry(
        LogEntry(
          id: '',
          cropId: c,
          kind: EntryKind.medicine,
          date: '2027-02-01',
          recordedAt: '',
          name: 'Brand',
          activeIngredient: 'chloramphenicol',
          qtyMilli: 1000,
          unit: 'kg',
          withdrawalDays: 7,
        ),
      ),
      isEmpty,
    );
    final m = s.book.entries.single;
    expect(m.bannedAtEntry, ['Chloramphenicol']);
    expect(m.lastDoseDate, '2027-02-01');
  });

  test('strike-out keeps the original and needs a reason', () async {
    final s = await storeWith({});
    final c = await cropIn(s);
    await s.addEntry(
      LogEntry(
        id: '',
        cropId: c,
        kind: EntryKind.feed,
        date: '2027-02-09',
        recordedAt: '',
        feedGrams: 1000,
      ),
    );
    final id = s.book.entries.single.id;
    expect(await s.strikeOut(id, ''), contains(contains('Say why')));
    expect(await s.strikeOut(id, 'wrong pond'), isEmpty);
    expect(s.book.entries, hasLength(2));
  });

  test('ponds and crops with records cannot be deleted', () async {
    final s = await storeWith({});
    final c = await cropIn(s);
    await s.addEntry(
      LogEntry(
        id: '',
        cropId: c,
        kind: EntryKind.feed,
        date: '2027-02-09',
        recordedAt: '',
        feedGrams: 1000,
      ),
    );
    expect(await s.deleteCrop(c), contains('stays in the record'));
    expect(
      await s.deletePond(s.book.ponds.single.id),
      contains('stays in the record'),
    );
  });

  test('the log survives a restart', () async {
    final s = await storeWith({});
    await cropIn(s);
    final again = PondStore(
      PondRepository(await SharedPreferences.getInstance()),
      clock: clock,
    );
    expect(again.book.crops.single.name, 'Crop 1');
    expect(again.damagedData, isNull);
  });

  test('correcting a medicine after its name left the banned list keeps the '
      'flag', () async {
    final s = await storeWith({});
    final c = await cropIn(s);
    expect(await s.setBannedList(['Chloramphenicol'], 'test'), isNull);
    LogEntry dose({String? supersedes, String reason = ''}) => LogEntry(
      id: '',
      cropId: c,
      kind: EntryKind.medicine,
      date: '2027-02-01',
      recordedAt: '',
      name: 'CAP 20',
      activeIngredient: 'chloramphenicol',
      qtyMilli: 1000,
      unit: 'kg',
      withdrawalDays: 7,
      supersedes: supersedes,
      reason: reason,
    );
    expect(await s.addEntry(dose()), isEmpty);
    final first = s.book.entries.single;
    expect(first.bannedAtEntry, ['Chloramphenicol']);
    // The list is replaced without that name, then the dose is corrected.
    expect(await s.setBannedList(['Nitrofurazone'], 'newer list'), isNull);
    expect(
      await s.addEntry(dose(supersedes: first.id, reason: 'quantity')),
      isEmpty,
    );
    final fixed = s.book.entries.last;
    expect(fixed.bannedAtEntry, ['Chloramphenicol']);
    final crop = s.book.cropById(c)!.withPlannedHarvest('2027-06-01');
    final h = HarvestCheck.of(crop, s.book, '2027-02-10');
    expect(h.findings, contains(Finding.bannedRecorded));
    expect(h.blocking, isTrue);
  });
}
