import 'package:aquaculture_pond_log/data/pond_repository.dart';
import 'package:aquaculture_pond_log/data/pond_store.dart';
import 'package:aquaculture_pond_log/domain/model.dart';
import 'package:aquaculture_pond_log/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The real app, real store and real screens over the test storage plugin,
/// on a 390x844 phone, at normal text size and at 1.3x. Any overflow or
/// exception fails the test.
Future<PondStore> pumpApp(WidgetTester tester, double textScale) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({});
  final store = PondStore(
    PondRepository(await SharedPreferences.getInstance()),
    clock: () => DateTime(2027, 2, 10, 9, 30),
  );
  await tester.pumpWidget(PondLogApp(store: store));
  await tester.pumpAndSettle();
  return store;
}

/// Scrolls the page's list until [f] is built, then onto the screen.
Future<void> reveal(WidgetTester tester, Finder f) async {
  if (f.evaluate().isEmpty) {
    final list = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    // Back to the top first, then down until it is built.
    await tester.fling(list, const Offset(0, 5000), 8000);
    await tester.pumpAndSettle();
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 200, scrollable: list);
    }
  }
  await tester.ensureVisible(f.last);
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await reveal(tester, f);
  await tester.tap(f.last);
  await tester.pumpAndSettle();
}

Future<void> fill(WidgetTester tester, String label, String value) async {
  final f = find.widgetWithText(TextField, label);
  await reveal(tester, f);
  await tester.enterText(f.last, value);
  await tester.pump();
}

void clearSnack(WidgetTester tester) => tester
    .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
    .removeCurrentSnackBar();

Future<void> walkEveryScreen(WidgetTester tester, double scale) async {
  final store = await pumpApp(tester, scale);
  expect(find.text('No ponds yet'), findsOneWidget);

  // Settings: banned list.
  await tester.tap(find.byTooltip('Settings'));
  await tester.pumpAndSettle();
  await fill(tester, 'One substance per line', 'Chloramphenicol');
  await tapText(tester, 'Save banned list');
  expect(store.book.bannedList, ['Chloramphenicol']);
  await reveal(tester, find.textContaining('not tamper-evident'));
  expect(find.textContaining('not tamper-evident'), findsOneWidget);
  clearSnack(tester);
  await tester.pageBack();
  await tester.pumpAndSettle();

  // A pond, and the same name typed another way is refused.
  await tapText(tester, 'Add pond');
  await fill(tester, 'Pond name', 'Pond 1');
  await tapText(tester, 'Add');
  await tapText(tester, 'Add pond');
  await fill(tester, 'Pond name', 'pond-1');
  await tapText(tester, 'Add');
  expect(find.textContaining('already in the log'), findsOneWidget);
  expect(store.book.ponds, hasLength(1));
  clearSnack(tester);
  await tester.pumpAndSettle();

  await tapText(tester, 'Pond 1');
  await tester.tap(find.byTooltip('Edit pond details'));
  await tester.pumpAndSettle();
  await fill(tester, 'Registration number (CAA / BFAR)', 'TEST-REG-1');
  await tapText(tester, 'Save');
  expect(store.book.ponds.single.registration, 'TEST-REG-1');

  await tapText(tester, 'Start crop');
  await fill(tester, 'Crop name', 'Crop 1');
  await fill(tester, 'Species stocked', 'P. vannamei');
  await fill(tester, 'Stocking date (yyyy-mm-dd)', '2027-01-05');
  await tapText(tester, 'Start');
  await tapText(tester, 'Crop 1 · P. vannamei');
  expect(find.text('No planned harvest date set'), findsOneWidget);

  // Feed.
  await tapText(tester, 'Feed');
  await fill(tester, 'Feed given (kg)', '12.5');
  await tapText(tester, 'Save to the log');
  clearSnack(tester);
  await tester.pumpAndSettle();

  // Water: refused without a time, saved with one.
  await tapText(tester, 'Water quality');
  await fill(tester, 'Dissolved oxygen (mg/L)', '4.2');
  await tapText(tester, 'Save to the log');
  expect(find.text('Not saved'), findsOneWidget);
  await fill(tester, 'Time of reading (HH:MM, 24-hour)', '05:30');
  await fill(tester, 'pH', '7.9');
  await tapText(tester, 'Save to the log');
  clearSnack(tester);
  await tester.pumpAndSettle();

  // Other forms open cleanly.
  for (final k in ['Water exchange', 'Other input']) {
    await tapText(tester, k);
    expect(find.text('Save to the log'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  // Medicine: last dose 2027-02-08, 7 days → clear from 2027-02-16.
  await tapText(tester, 'Medicine / antibiotic');
  await fill(tester, 'First dose day (yyyy-mm-dd)', '2027-02-06');
  await fill(tester, 'Product name (as on the pack)', 'Brand T');
  await fill(tester, 'Active ingredient (from the label)', 'oxytetracycline');
  await fill(tester, 'Dose quantity', '2');
  await tester.ensureVisible(find.text('Pick a unit'));
  await tester.tap(find.text('Pick a unit'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('kg').last);
  await tester.pumpAndSettle();
  await fill(tester, 'Last dose day (yyyy-mm-dd)', '2027-02-08');
  await fill(tester, 'Withdrawal period (days)', '7');
  await tapText(tester, 'Save to the log');
  clearSnack(tester);
  await tester.pumpAndSettle();
  final med = store.book.entries.singleWhere(
    (e) => e.kind == EntryKind.medicine,
  );
  expect(med.withdrawalDays, 7);
  expect(med.lastDoseDate, '2027-02-08');

  // Planned harvest on the last withdrawal day is blocked.
  await tapText(tester, 'Set harvest date');
  await tester.enterText(find.byType(TextField).last, '2027-02-15');
  await tapText(tester, 'Save');
  expect(
    find.text('DO NOT HARVEST on 2027-02-15: inside a withdrawal period'),
    findsOneWidget,
  );
  expect(find.textContaining('clear from 2027-02-16'), findsWidgets);

  // Correct the feed entry through its detail sheet.
  final feedTile = find.ancestor(
    of: find.textContaining('12.5 kg'),
    matching: find.byType(ListTile),
  );
  await reveal(tester, feedTile);
  await tester.tap(feedTile.last);
  await tester.pumpAndSettle();
  await tapText(tester, 'Correct this entry');
  await fill(tester, 'Why is it being corrected? (required)', 'scale error');
  await fill(tester, 'Feed given (kg)', '10');
  await tapText(tester, 'Save correction');
  clearSnack(tester);
  await tester.pumpAndSettle();
  expect(find.textContaining('REPLACED'), findsOneWidget);
  expect(
    store.book.entries.where((e) => e.kind == EntryKind.feed),
    hasLength(2),
  );

  await tapText(tester, 'How the withdrawal clock counts');

  // Back to the pond: the history preview.
  await tester.pageBack();
  await tester.pumpAndSettle();
  await tapText(tester, 'Preview');
  expect(find.textContaining('NOT a form prescribed'), findsOneWidget);
  expect(find.textContaining('replaced by'), findsOneWidget);
  await tester.pageBack();
  await tester.pumpAndSettle();
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.textContaining('DO NOT HARVEST'), findsOneWidget);
}

void main() {
  testWidgets('every screen at 390x844', (t) => walkEveryScreen(t, 1.0));
  testWidgets('every screen at text scale 1.3', (t) => walkEveryScreen(t, 1.3));

  testWidgets('a damaged log opens to a warning, not an empty log', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      PondRepository.storageKey: '{"format":1,"ponds":[',
    });
    final store = PondStore(
      PondRepository(await SharedPreferences.getInstance()),
    );
    await tester.pumpWidget(PondLogApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('The saved log could not be read'), findsOneWidget);
    expect(find.text('Add pond'), findsNothing);
    expect(find.text('No ponds yet'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Copy damaged data'), findsOneWidget);
  });
}
