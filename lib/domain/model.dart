/// The pond log: ponds, the crops grown in them, and the append-only list of
/// entries recorded against each crop.
///
/// The entries are a register a processor or an inspector may ask to see, so
/// there is no edit path and no delete path for them. A mistake is fixed by a
/// NEW entry that names the one it replaces ([LogEntry.supersedes]) and says
/// why; the original stays in the book and in every export, marked as
/// replaced. Totals are always worked out from the entries, never stored.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'names.dart';
import 'quantity.dart';

/// Scales of the fixed-point fields, in one place.
const int feedScale = 3; // kg, held as grams
const int doScale = 2; // mg/L, hundredths
const int phScale = 2; // pH units, hundredths
const int salinityScale = 1; // ppt (g/L), tenths
const int tanScale = 3; // mg/L total ammonia-nitrogen, thousandths
const int qtyScale = 3; // input and medicine quantities, thousandths

/// Plausible ranges. A value outside one is almost always a typo (75 for
/// 7.5), so it is refused rather than logged.
const int maxFeedGrams = 5000000; // 5 tonnes in one entry
const int maxDo = 3000; // 30.00 mg/L
const int maxPh = 1400; // 14.00
const int maxSalinity = 800; // 80.0 ppt
const int maxTan = 100000; // 100.000 mg/L
const int maxWithdrawalDays = 365;

enum EntryKind {
  feed('feed', 'Feed'),
  water('water', 'Water quality'),
  exchange('exchange', 'Water exchange'),
  input('input', 'Other input'),
  medicine('medicine', 'Medicine / antibiotic'),

  /// Strikes out an earlier entry made in error. Carries no data of its own.
  voided('void', 'Struck out');

  const EntryKind(this.code, this.label);
  final String code;
  final String label;

  static EntryKind? fromCode(Object? code) {
    for (final k in values) {
      if (k.code == code) return k;
    }
    return null;
  }
}

/// Units for input and medicine quantities. Feed is always kg.
const List<String> quantityUnits = <String>['kg', 'g', 'L', 'mL', 'bag'];

class Pond {
  const Pond({
    required this.id,
    required this.name,
    this.registration = '',
    this.area = '',
  });

  final String id;
  final String name;

  /// CAA (India) or BFAR (Philippines) registration number exactly as it is
  /// printed on the farmer's own certificate. The tool does not check it.
  final String registration;

  /// Free text, e.g. "0.8 ha". Not used in any calculation.
  final String area;

  Pond copyWith({String? name, String? registration, String? area}) => Pond(
    id: id,
    name: name ?? this.name,
    registration: registration ?? this.registration,
    area: area ?? this.area,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'registration': registration,
    'area': area,
  };

  static Pond fromJson(Map<String, Object?> j) => Pond(
    id: _str(j['id']),
    name: _str(j['name']),
    registration: _str(j['registration']),
    area: _str(j['area']),
  );
}

/// One crop (culture cycle) in one pond, from stocking to harvest.
class Crop {
  const Crop({
    required this.id,
    required this.pondId,
    required this.name,
    required this.species,
    required this.stockingDate,
    this.plannedHarvest,
  });

  final String id;
  final String pondId;
  final String name;
  final String species;
  final String stockingDate;

  /// The date the farmer plans to harvest, checked against every withdrawal
  /// clock. `null` until set.
  final String? plannedHarvest;

  Crop withPlannedHarvest(String? date) => Crop(
    id: id,
    pondId: pondId,
    name: name,
    species: species,
    stockingDate: stockingDate,
    plannedHarvest: date,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'pondId': pondId,
    'name': name,
    'species': species,
    'stockingDate': stockingDate,
    'plannedHarvest': plannedHarvest,
  };

  static Crop fromJson(Map<String, Object?> j) => Crop(
    id: _str(j['id']),
    pondId: _str(j['pondId']),
    name: _str(j['name']),
    species: _str(j['species']),
    stockingDate: _str(j['stockingDate']),
    plannedHarvest: j['plannedHarvest'] is String
        ? j['plannedHarvest'] as String
        : null,
  );
}

/// One line in a crop's log. Which fields are filled depends on [kind].
class LogEntry {
  const LogEntry({
    required this.id,
    required this.cropId,
    required this.kind,
    required this.date,
    required this.recordedAt,
    this.supersedes,
    this.reason = '',
    this.note = '',
    this.feedGrams,
    this.feedName = '',
    this.time = '',
    this.doCenti,
    this.phCenti,
    this.salinityDeci,
    this.tanMilli,
    this.exchangePercent,
    this.name = '',
    this.activeIngredient = '',
    this.qtyMilli,
    this.unit = '',
    this.purpose = '',
    this.lastDoseDate = '',
    this.withdrawalDays,
    this.prescribedBy = '',
    this.bannedAtEntry = const <String>[],
  });

  final String id;
  final String cropId;
  final EntryKind kind;

  /// The day the event happened, as the farmer states it (`yyyy-mm-dd`).
  /// For a medicine course, the FIRST dose day.
  final String date;

  /// When this line was written into the book, UTC ISO-8601, taken from the
  /// phone clock at the moment of saving. Not editable.
  final String recordedAt;

  /// Id of the entry this one replaces (a correction) or strikes out
  /// ([EntryKind.voided]).
  final String? supersedes;

  /// Why the earlier entry was corrected or struck out. Required whenever
  /// [supersedes] is set.
  final String reason;
  final String note;

  // feed
  final int? feedGrams;
  final String feedName;

  // water quality
  /// Clock time of the reading, `HH:MM`. Dissolved oxygen swings through the
  /// day, so a reading without its time cannot be read at all.
  final String time;
  final int? doCenti;
  final int? phCenti;
  final int? salinityDeci;

  /// Total ammonia-nitrogen (TAN), as most pond test kits report it. Not
  /// un-ionised ammonia (NH3).
  final int? tanMilli;

  // exchange
  /// Share of the pond's water replaced, whole percent.
  final int? exchangePercent;

  // input and medicine
  /// Product or input name as on the pack.
  final String name;
  final String activeIngredient;
  final int? qtyMilli;
  final String unit;

  // medicine
  final String purpose;

  /// Last dose day of the course (`yyyy-mm-dd`); equal to [date] for a single
  /// dose. The withdrawal clock runs from here, not from the first dose.
  final String lastDoseDate;

  /// Withdrawal period in whole days, from the product label or the vet.
  /// `null` means the farmer did not know it — never treated as zero.
  final int? withdrawalDays;
  final String prescribedBy;

  /// Entries on the banned list at the moment this entry was saved. Kept
  /// inside the entry so that editing the list later cannot make a past use
  /// of a banned substance read clean.
  final List<String> bannedAtEntry;

  bool get isCorrection => supersedes != null && kind != EntryKind.voided;

  /// The medicine course's last dose day, falling back to [date].
  String get courseEnd => lastDoseDate.isEmpty ? date : lastDoseDate;

  Map<String, Object?> toJson() => {
    'id': id,
    'cropId': cropId,
    'kind': kind.code,
    'date': date,
    'recordedAt': recordedAt,
    if (supersedes != null) 'supersedes': supersedes,
    if (reason.isNotEmpty) 'reason': reason,
    if (note.isNotEmpty) 'note': note,
    if (feedGrams != null) 'feedGrams': feedGrams,
    if (feedName.isNotEmpty) 'feedName': feedName,
    if (time.isNotEmpty) 'time': time,
    if (doCenti != null) 'doCenti': doCenti,
    if (phCenti != null) 'phCenti': phCenti,
    if (salinityDeci != null) 'salinityDeci': salinityDeci,
    if (tanMilli != null) 'tanMilli': tanMilli,
    if (exchangePercent != null) 'exchangePercent': exchangePercent,
    if (name.isNotEmpty) 'name': name,
    if (activeIngredient.isNotEmpty) 'activeIngredient': activeIngredient,
    if (qtyMilli != null) 'qtyMilli': qtyMilli,
    if (unit.isNotEmpty) 'unit': unit,
    if (purpose.isNotEmpty) 'purpose': purpose,
    if (lastDoseDate.isNotEmpty) 'lastDoseDate': lastDoseDate,
    if (withdrawalDays != null) 'withdrawalDays': withdrawalDays,
    if (prescribedBy.isNotEmpty) 'prescribedBy': prescribedBy,
    if (bannedAtEntry.isNotEmpty) 'bannedAtEntry': bannedAtEntry,
  };

  static LogEntry fromJson(Map<String, Object?> j) {
    final kind = EntryKind.fromCode(j['kind']);
    if (kind == null) {
      throw FormatException('Unknown entry kind: ${j['kind']}');
    }
    final id = _str(j['id']);
    final date = _str(j['date']);
    if (id.isEmpty || !isDate(date)) {
      throw const FormatException('An entry has no id or no valid date');
    }
    return LogEntry(
      id: id,
      cropId: _str(j['cropId']),
      kind: kind,
      date: date,
      recordedAt: _str(j['recordedAt']),
      supersedes: j['supersedes'] is String ? j['supersedes'] as String : null,
      reason: _str(j['reason']),
      note: _str(j['note']),
      feedGrams: _int(j['feedGrams']),
      feedName: _str(j['feedName']),
      time: _str(j['time']),
      doCenti: _int(j['doCenti']),
      phCenti: _int(j['phCenti']),
      salinityDeci: _int(j['salinityDeci']),
      tanMilli: _int(j['tanMilli']),
      exchangePercent: _int(j['exchangePercent']),
      name: _str(j['name']),
      activeIngredient: _str(j['activeIngredient']),
      qtyMilli: _int(j['qtyMilli']),
      unit: _str(j['unit']),
      purpose: _str(j['purpose']),
      lastDoseDate: _str(j['lastDoseDate']),
      withdrawalDays: _int(j['withdrawalDays']),
      prescribedBy: _str(j['prescribedBy']),
      bannedAtEntry: (j['bannedAtEntry'] is List)
          ? (j['bannedAtEntry'] as List).whereType<String>().toList()
          : const <String>[],
    );
  }
}

/// Everything on the phone: one farm's log.
class PondBook {
  const PondBook({
    this.farmName = '',
    this.ponds = const <Pond>[],
    this.crops = const <Crop>[],
    this.entries = const <LogEntry>[],
    this.bannedList = const <String>[],
    this.bannedListSource = '',
  });

  static const PondBook empty = PondBook();

  /// Storage format version, so a later change can migrate instead of guess.
  static const int formatVersion = 1;

  final String farmName;
  final List<Pond> ponds;
  final List<Crop> crops;

  /// Append-only. Never edited, never removed (see the library comment).
  final List<LogEntry> entries;

  /// Substances the farmer has listed as banned for their market, typed from
  /// the official list they were given. The app ships it EMPTY: it holds no
  /// drug data of its own.
  final List<String> bannedList;

  /// Where the farmer took [bannedList] from, and its date.
  final String bannedListSource;

  Pond? pondById(String id) => _firstWhere(ponds, (p) => p.id == id);
  Crop? cropById(String id) => _firstWhere(crops, (c) => c.id == id);
  LogEntry? entryById(String id) => _firstWhere(entries, (e) => e.id == id);

  /// An existing pond with the same name once case, spaces and punctuation
  /// are ignored ("Pond 1" = "pond-1").
  Pond? pondNamed(String name) =>
      _firstWhere(ponds, (p) => sameName(p.name, name));

  List<Crop> cropsOf(String pondId) =>
      crops.where((c) => c.pondId == pondId).toList()
        ..sort((a, b) => b.stockingDate.compareTo(a.stockingDate));

  List<LogEntry> entriesOf(String cropId) =>
      entries.where((e) => e.cropId == cropId).toList();

  PondBook copyWith({
    String? farmName,
    List<Pond>? ponds,
    List<Crop>? crops,
    List<LogEntry>? entries,
    List<String>? bannedList,
    String? bannedListSource,
  }) => PondBook(
    farmName: farmName ?? this.farmName,
    ponds: ponds ?? this.ponds,
    crops: crops ?? this.crops,
    entries: entries ?? this.entries,
    bannedList: bannedList ?? this.bannedList,
    bannedListSource: bannedListSource ?? this.bannedListSource,
  );

  Map<String, Object?> toJson() => {
    'format': formatVersion,
    'farmName': farmName,
    'ponds': ponds.map((p) => p.toJson()).toList(),
    'crops': crops.map((c) => c.toJson()).toList(),
    'entries': entries.map((e) => e.toJson()).toList(),
    'bannedList': bannedList,
    'bannedListSource': bannedListSource,
  };

  /// Reads a stored book. Throws [FormatException] for anything that is not
  /// a complete book of this format — the caller must refuse to open it
  /// rather than show an empty log.
  static PondBook fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Not a pond log');
    final j = json.cast<String, Object?>();
    if (j['format'] != formatVersion) {
      throw FormatException('Unknown log format: ${j['format']}');
    }
    List<Map<String, Object?>> list(String key) {
      final v = j[key];
      if (v is! List) throw FormatException('Missing $key');
      return v.map((e) {
        if (e is! Map) throw FormatException('Bad item in $key');
        return e.cast<String, Object?>();
      }).toList();
    }

    return PondBook(
      farmName: _str(j['farmName']),
      ponds: list('ponds').map(Pond.fromJson).toList(),
      crops: list('crops').map(Crop.fromJson).toList(),
      entries: list('entries').map(LogEntry.fromJson).toList(),
      bannedList: (j['bannedList'] is List)
          ? (j['bannedList'] as List).whereType<String>().toList()
          : const <String>[],
      bannedListSource: _str(j['bannedListSource']),
    );
  }
}

/// Everything wrong with [e] as a new line for [book], as sentences a farmer
/// can act on. Empty means it may be saved. [today] is the phone's date at
/// the moment of saving.
List<String> validateEntry(LogEntry e, PondBook book, String today) {
  final errors = <String>[];
  final crop = book.cropById(e.cropId);
  if (crop == null) return <String>['This crop is not in the book.'];
  if (book.entryById(e.id) != null) errors.add('This entry is already saved.');

  if (!isDate(e.date)) {
    errors.add('Enter the date as yyyy-mm-dd.');
  } else {
    if (e.date.compareTo(today) > 0) {
      errors.add('The date is in the future. Log what has happened.');
    }
    if (e.date.compareTo(crop.stockingDate) < 0) {
      errors.add(
        'The date is before this crop was stocked '
        '(${crop.stockingDate}).',
      );
    }
  }

  if (e.supersedes != null) {
    final old = book.entryById(e.supersedes!);
    if (old == null || old.cropId != e.cropId) {
      errors.add('The entry being corrected is not in this crop.');
    } else if (old.kind == EntryKind.voided) {
      errors.add('A strike-out cannot itself be corrected.');
    } else if (book.entries.any((x) => x.supersedes == old.id)) {
      errors.add(
        'That entry has already been corrected or struck out. '
        'Correct the newest version instead.',
      );
    } else if (e.kind != EntryKind.voided && e.kind != old.kind) {
      errors.add('A correction must be the same kind of entry.');
    }
    if (e.reason.trim().isEmpty) {
      errors.add('Say why the earlier entry is being replaced.');
    }
  } else if (e.kind == EntryKind.voided) {
    errors.add('A strike-out must name the entry it strikes out.');
  }

  switch (e.kind) {
    case EntryKind.feed:
      final g = e.feedGrams;
      if (g == null || g <= 0) {
        errors.add('Enter the feed given, in kg (e.g. 12.5).');
      } else if (g > maxFeedGrams) {
        errors.add(
          'More than ${formatFixed(maxFeedGrams, feedScale)} kg in '
          'one entry — check the figure.',
        );
      }
    case EntryKind.water:
      if (!isClockTime(e.time)) {
        errors.add(
          'Enter the time of the reading as HH:MM (24-hour). '
          'Oxygen changes through the day.',
        );
      }
      if (e.doCenti == null &&
          e.phCenti == null &&
          e.salinityDeci == null &&
          e.tanMilli == null) {
        errors.add('Enter at least one reading.');
      }
      _range(errors, e.doCenti, maxDo, doScale, 'Dissolved oxygen', 'mg/L');
      _range(errors, e.phCenti, maxPh, phScale, 'pH', '');
      _range(
        errors,
        e.salinityDeci,
        maxSalinity,
        salinityScale,
        'Salinity',
        'ppt',
      );
      _range(errors, e.tanMilli, maxTan, tanScale, 'Total ammonia-N', 'mg/L');
    case EntryKind.exchange:
      final p = e.exchangePercent;
      if (p == null || p < 1 || p > 100) {
        errors.add('Enter the share of water exchanged, 1 to 100 %.');
      }
    case EntryKind.input:
      if (e.name.trim().isEmpty) errors.add('Name the input.');
      _qty(errors, e);
    case EntryKind.medicine:
      if (e.name.trim().isEmpty) errors.add('Name the product.');
      if (e.activeIngredient.trim().isEmpty) {
        errors.add(
          'Enter the active ingredient from the label. '
          'It is what a residue test looks for.',
        );
      }
      _qty(errors, e);
      if (!isDate(e.courseEnd)) {
        errors.add('Enter the last dose day as yyyy-mm-dd.');
      } else if (isDate(e.date)) {
        if (e.courseEnd.compareTo(e.date) < 0) {
          errors.add('The last dose day is before the first dose day.');
        }
        if (e.courseEnd.compareTo(today) > 0) {
          errors.add(
            'The last dose day is in the future. Log the course '
            'when it ends, or log the doses given so far.',
          );
        }
      }
      final w = e.withdrawalDays;
      if (w != null && (w < 0 || w > maxWithdrawalDays)) {
        errors.add(
          'Withdrawal period must be 0 to $maxWithdrawalDays days, '
          'or left as "not known".',
        );
      }
    case EntryKind.voided:
      break;
  }
  return errors;
}

void _range(
  List<String> errors,
  int? v,
  int max,
  int scale,
  String label,
  String unit,
) {
  if (v == null) return;
  if (v < 0 || v > max) {
    errors.add(
      '$label must be 0 to ${formatFixed(max, scale)}'
      '${unit.isEmpty ? '' : ' $unit'} — check the figure.',
    );
  }
}

void _qty(List<String> errors, LogEntry e) {
  if (e.qtyMilli == null || e.qtyMilli! <= 0) {
    errors.add('Enter the quantity used.');
  }
  if (!quantityUnits.contains(e.unit)) errors.add('Pick a unit.');
}

String _str(Object? v) => v is String ? v : '';
int? _int(Object? v) => v is int ? v : null;

T? _firstWhere<T>(Iterable<T> items, bool Function(T) test) {
  for (final i in items) {
    if (test(i)) return i;
  }
  return null;
}
