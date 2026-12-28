/// The per-pond input-and-residue history, as plain text and as CSV.
///
/// THIS IS THE ONE FILE THAT DEFINES THE EXPORT LAYOUT. It is this app's own
/// working layout. It is NOT a form prescribed by the Coastal Aquaculture
/// Authority, BFAR, a processor or any buyer, and the export says so at the
/// top. Every entry is included — corrected and struck-out ones too, marked —
/// so the history a processor reads is the whole history.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'harvest_check.dart';
import 'model.dart';
import 'quantity.dart';
import 'replay.dart';

const String layoutNotice =
    'Working layout of the Open MSME pond log app. This is NOT a form '
    'prescribed by the Coastal Aquaculture Authority, BFAR, a processor or a '
    'buyer. Check what your processor or the authority asks for before you '
    'hand it over.';

/// Quotes a CSV field when needed, per RFC 4180. A field that a spreadsheet
/// would run as a formula (starting = + - @) is prefixed with an apostrophe.
String csvEscape(String field) {
  var f = field;
  if (f.isNotEmpty && '=+-@'.contains(f[0])) f = "'$f";
  final needsQuotes =
      f.contains(',') ||
      f.contains('"') ||
      f.contains('\n') ||
      f.contains('\r');
  return needsQuotes ? '"${f.replaceAll('"', '""')}"' : f;
}

String _status(LogEntry e, List<LogEntry> all) {
  switch (statusOf(e, all)) {
    case EntryStatus.counts:
      return e.isCorrection ? 'counts (correction)' : 'counts';
    case EntryStatus.corrected:
      return 'replaced by ${replacementOf(e, all)!.id}';
    case EntryStatus.struckOut:
      return 'struck out by ${replacementOf(e, all)!.id}';
    case EntryStatus.strikeOut:
      return 'strike-out';
  }
}

/// A short description of what an entry says, used in the text history,
/// the CSV and on screen.
String describe(LogEntry e) {
  String q(int? v, int s) => v == null ? '' : formatFixed(v, s);
  switch (e.kind) {
    case EntryKind.feed:
      return '${q(e.feedGrams, feedScale)} kg'
          '${e.feedName.isEmpty ? '' : ' ${e.feedName}'}';
    case EntryKind.water:
      final parts = <String>[
        if (e.doCenti != null) 'DO ${q(e.doCenti, doScale)} mg/L',
        if (e.phCenti != null) 'pH ${q(e.phCenti, phScale)}',
        if (e.salinityDeci != null)
          'salinity ${q(e.salinityDeci, salinityScale)} ppt',
        if (e.tanMilli != null) 'TAN ${q(e.tanMilli, tanScale)} mg/L',
      ];
      return '${e.time} ${parts.join(', ')}';
    case EntryKind.exchange:
      return '${e.exchangePercent}% of water exchanged';
    case EntryKind.input:
      return '${e.name} ${q(e.qtyMilli, qtyScale)} ${e.unit}';
    case EntryKind.medicine:
      final w = e.withdrawalDays == null
          ? 'withdrawal NOT KNOWN'
          : 'withdrawal ${e.withdrawalDays} d, clear from '
                '${WithdrawalClock(e).clearFrom}';
      final course = e.courseEnd == e.date ? '' : ' to ${e.courseEnd}';
      return '${e.name} (${e.activeIngredient}) ${q(e.qtyMilli, qtyScale)} '
          '${e.unit}, ${e.date}$course, $w';
    case EntryKind.voided:
      return 'strikes out ${e.supersedes}';
  }
}

/// Every entry of every crop of one pond as CSV, oldest event first.
String exportPondCsv(PondBook book, Pond pond) {
  final rows = <String>[
    'pond,registration,crop,species,entry_id,event_date,recorded_at_utc,kind,'
        'status,supersedes,reason,feed_kg,feed_name,reading_time,do_mg_l,ph,'
        'salinity_ppt,tan_mg_l,exchange_pct,product_or_input,'
        'active_ingredient,quantity,unit,purpose,last_dose_date,'
        'withdrawal_days,clear_from,prescribed_by,banned_list_match_at_entry,'
        'note',
  ];
  for (final crop in book.cropsOf(pond.id).reversed) {
    final all = book.entriesOf(crop.id)..sort(byEventThenRecorded);
    for (final e in all) {
      String q(int? v, int s) => v == null ? '' : formatFixed(v, s);
      final med = e.kind == EntryKind.medicine;
      rows.add(
        <String>[
          pond.name,
          pond.registration,
          crop.name,
          crop.species,
          e.id,
          e.date,
          e.recordedAt,
          e.kind.code,
          _status(e, all),
          e.supersedes ?? '',
          e.reason,
          q(e.feedGrams, feedScale),
          e.feedName,
          e.time,
          q(e.doCenti, doScale),
          q(e.phCenti, phScale),
          q(e.salinityDeci, salinityScale),
          q(e.tanMilli, tanScale),
          e.exchangePercent?.toString() ?? '',
          e.name,
          e.activeIngredient,
          q(e.qtyMilli, qtyScale),
          e.unit,
          e.purpose,
          med ? e.courseEnd : '',
          med ? (e.withdrawalDays?.toString() ?? 'not known') : '',
          med ? (WithdrawalClock(e).clearFrom ?? 'unknown') : '',
          e.prescribedBy,
          e.bannedAtEntry.join('; '),
          e.note,
        ].map(csvEscape).join(','),
      );
    }
  }
  return '${rows.join('\n')}\n';
}

/// The readable history a processor or inspector is handed: per crop, the
/// harvest check, every medicine, every input, feed and water summary, and
/// the full entry list with corrections shown.
String exportPondHistory(PondBook book, Pond pond, String today) {
  final out = <String>[
    'INPUT AND RESIDUE HISTORY — ${pond.name}',
    if (book.farmName.isNotEmpty) 'Farm: ${book.farmName}',
    'Registration (as entered by the farmer, not checked): '
        '${pond.registration.isEmpty ? 'not entered' : pond.registration}',
    'Prepared: $today',
    '',
    layoutNotice,
    '',
    'Banned-substance list used: '
        '${book.bannedList.isEmpty ? 'EMPTY — nothing was checked against a banned list' : book.bannedList.join(', ')}',
    if (book.bannedList.isNotEmpty)
      'Banned list source (as entered): '
          '${book.bannedListSource.isEmpty ? 'not stated' : book.bannedListSource}',
    'Withdrawal rule: $clockRule',
  ];
  final crops = book.cropsOf(pond.id).reversed.toList();
  if (crops.isEmpty) out.addAll(['', 'No crops recorded for this pond.']);
  for (final crop in crops) {
    final all = book.entriesOf(crop.id)..sort(byEventThenRecorded);
    final t = CropTotals.of(all);
    final check = HarvestCheck.of(crop, book, today);
    out.addAll([
      '',
      '== Crop: ${crop.name} — ${crop.species} ==',
      'Stocked: ${crop.stockingDate}',
      'Planned harvest: ${crop.plannedHarvest ?? 'not set'}',
      'Harvest check: ${check.headline}',
      for (final d in check.details()) '  - $d',
      '',
      'Medicines and antibiotics (${t.medicines.length}):',
      if (t.medicines.isEmpty) '  none recorded in this log',
      for (final m in t.medicines)
        '  ${describe(m)}'
            '${m.purpose.isEmpty ? '' : '; for ${m.purpose}'}'
            '${m.prescribedBy.isEmpty ? '' : '; advised by ${m.prescribedBy}'}',
      'Other inputs (${t.inputs.length}):',
      if (t.inputs.isEmpty) '  none recorded in this log',
      for (final i in t.inputs) '  ${i.date} ${describe(i)}',
      'Feed: ${formatFixed(t.feedGrams, feedScale)} kg over '
          '${t.feedDays} logged days',
      'Water readings: ${t.waterReadings.length}'
          '${t.lowestDo == null ? '' : '; lowest DO ${formatFixed(t.lowestDo!.doCenti!, doScale)} mg/L on ${t.lowestDo!.date} at ${t.lowestDo!.time}'}',
      'Water exchanges: ${t.exchanges.length}',
      '',
      'Every entry (event date · kind · what · status · recorded):',
      if (all.isEmpty) '  no entries',
      for (final e in all)
        '  ${e.date} · ${e.kind.label} · ${describe(e)} · ${_status(e, all)}'
            '${e.reason.isEmpty ? '' : ' (reason: ${e.reason})'}'
            ' · ${e.recordedAt} · ${e.id}',
    ]);
  }
  return '${out.join('\n')}\n';
}
