import 'package:flutter/foundation.dart';

import '../domain/dates.dart';
import '../domain/harvest_check.dart';
import '../domain/model.dart';
import '../domain/names.dart';
import 'pond_repository.dart';

/// Holds the log the app is showing and writes every change to the phone.
///
/// A change reaches memory only AFTER the phone has stored it: if the write
/// fails, the screen keeps showing what is really saved, and says why.
class PondStore extends ChangeNotifier {
  PondStore(this._repository, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    final r = _repository.load();
    _book = r.book;
    damagedData = r.damaged;
  }

  final PondRepository _repository;
  final DateTime Function() _clock;

  late PondBook _book;
  PondBook get book => _book;

  /// Set when the stored log could not be read. While set, nothing is saved.
  String? damagedData;

  String? _saveError;
  String? get saveError => _saveError;

  bool get isPersistent => _repository.isPersistent;

  /// The phone's date right now, read at the moment it is needed.
  String today() => isoOf(_clock());

  int _sequence = 0;
  String _newId(String prefix) {
    _sequence++;
    final stamp = _clock().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// Saves [next]; returns an error sentence, or null when it was stored.
  Future<String?> _commit(PondBook next) async {
    if (damagedData != null) {
      return 'The stored log is damaged. Copy it out or start a new log in '
          'Settings before adding anything.';
    }
    final ok = await _repository.save(next);
    if (!ok) {
      _saveError = _repository.isPersistent
          ? 'This phone would not store the last change. It was not saved.'
          : 'This phone gave the app no storage. Nothing can be saved.';
      notifyListeners();
      return _saveError;
    }
    _book = next;
    _saveError = null;
    notifyListeners();
    return null;
  }

  /// Adds a pond. Refuses a name that is already used, ignoring case,
  /// spaces and punctuation, so "Pond 1" and "pond-1" stay one pond.
  Future<String?> addPond(
    String name, {
    String registration = '',
    String area = '',
  }) {
    final n = name.trim();
    if (n.isEmpty) return Future.value('Give the pond a name.');
    final clash = _book.pondNamed(n);
    if (clash != null) {
      return Future.value(
        '"${clash.name}" is already in the log. '
        'Use that pond, or pick a different name.',
      );
    }
    final pond = Pond(
      id: _newId('p'),
      name: n,
      registration: registration.trim(),
      area: area.trim(),
    );
    return _commit(_book.copyWith(ponds: [..._book.ponds, pond]));
  }

  Future<String?> updatePond(Pond pond) {
    final n = pond.name.trim();
    if (n.isEmpty) return Future.value('Give the pond a name.');
    final clash = _book.pondNamed(n);
    if (clash != null && clash.id != pond.id) {
      return Future.value('"${clash.name}" is already in the log.');
    }
    return _commit(
      _book.copyWith(
        ponds: [for (final p in _book.ponds) p.id == pond.id ? pond : p],
      ),
    );
  }

  /// A pond can only be removed while it has no crops: once anything is
  /// logged against it, it is part of the record.
  Future<String?> deletePond(String pondId) {
    if (_book.cropsOf(pondId).isNotEmpty) {
      return Future.value(
        'This pond has crops logged against it, so it '
        'stays in the record.',
      );
    }
    return _commit(
      _book.copyWith(ponds: _book.ponds.where((p) => p.id != pondId).toList()),
    );
  }

  Future<String?> addCrop({
    required String pondId,
    required String name,
    required String species,
    required String stockingDate,
  }) {
    if (_book.pondById(pondId) == null) return Future.value('No such pond.');
    if (name.trim().isEmpty) {
      return Future.value('Name the crop, e.g. "Crop 1 2027".');
    }
    if (species.trim().isEmpty) {
      return Future.value('Enter the species stocked.');
    }
    if (!isDate(stockingDate)) {
      return Future.value('Enter the stocking date as yyyy-mm-dd.');
    }
    if (stockingDate.compareTo(today()) > 0) {
      return Future.value('The stocking date is in the future.');
    }
    final clash = _book.cropsOf(pondId).where((c) => sameName(c.name, name));
    if (clash.isNotEmpty) {
      return Future.value('"${clash.first.name}" already exists in this pond.');
    }
    final crop = Crop(
      id: _newId('c'),
      pondId: pondId,
      name: name.trim(),
      species: species.trim(),
      stockingDate: stockingDate,
    );
    return _commit(_book.copyWith(crops: [..._book.crops, crop]));
  }

  Future<String?> setPlannedHarvest(String cropId, String? date) {
    final crop = _book.cropById(cropId);
    if (crop == null) return Future.value('No such crop.');
    if (date != null) {
      if (!isDate(date)) return Future.value('Enter the date as yyyy-mm-dd.');
      if (date.compareTo(crop.stockingDate) < 0) {
        return Future.value(
          'Harvest cannot be before stocking (${crop.stockingDate}).',
        );
      }
    }
    return _commit(
      _book.copyWith(
        crops: [
          for (final c in _book.crops)
            c.id == cropId ? c.withPlannedHarvest(date) : c,
        ],
      ),
    );
  }

  /// A crop can only be removed while nothing is logged against it.
  Future<String?> deleteCrop(String cropId) {
    if (_book.entriesOf(cropId).isNotEmpty) {
      return Future.value('This crop has entries, so it stays in the record.');
    }
    return _commit(
      _book.copyWith(crops: _book.crops.where((c) => c.id != cropId).toList()),
    );
  }

  /// Builds the entry the form describes, stamped with a new id, the time of
  /// saving, today's date if none was given, and — for a medicine — the
  /// banned-list matches at this moment.
  LogEntry stamp(LogEntry draft) {
    final date = draft.date.isEmpty ? today() : draft.date;
    final med = draft.kind == EntryKind.medicine;
    return LogEntry(
      id: _newId('e'),
      cropId: draft.cropId,
      kind: draft.kind,
      date: date,
      recordedAt: _clock().toUtc().toIso8601String(),
      supersedes: draft.supersedes,
      reason: draft.reason.trim(),
      note: draft.note.trim(),
      feedGrams: draft.feedGrams,
      feedName: draft.feedName.trim(),
      time: draft.time.trim(),
      doCenti: draft.doCenti,
      phCenti: draft.phCenti,
      salinityDeci: draft.salinityDeci,
      tanMilli: draft.tanMilli,
      exchangePercent: draft.exchangePercent,
      name: draft.name.trim(),
      activeIngredient: draft.activeIngredient.trim(),
      qtyMilli: draft.qtyMilli,
      unit: draft.unit,
      purpose: draft.purpose.trim(),
      lastDoseDate: med
          ? (draft.lastDoseDate.isEmpty ? date : draft.lastDoseDate)
          : '',
      withdrawalDays: draft.withdrawalDays,
      prescribedBy: draft.prescribedBy.trim(),
      // A correction keeps the banned names its original matched when it was
      // saved, if it still names that substance: editing the list and then
      // correcting the entry must not make a past use read clean.
      bannedAtEntry: med
          ? bannedMatches(
              draft.name,
              draft.activeIngredient,
              {
                ..._book.bannedList,
                ...?_book.entryById(draft.supersedes ?? '')?.bannedAtEntry,
              }.toList(),
            )
          : const <String>[],
    );
  }

  /// The only door into the register. Returns the problems found, or an
  /// empty list once the entry is stored.
  Future<List<String>> addEntry(LogEntry draft) async {
    final entry = stamp(draft);
    final problems = validateEntry(entry, _book, today());
    if (problems.isNotEmpty) return problems;
    final err = await _commit(
      _book.copyWith(entries: [..._book.entries, entry]),
    );
    return err == null ? const <String>[] : <String>[err];
  }

  /// Strikes out an entry made in error, with the reason. The original stays.
  Future<List<String>> strikeOut(String entryId, String reason) {
    final old = _book.entryById(entryId);
    if (old == null) return Future.value(const ['No such entry.']);
    return addEntry(
      LogEntry(
        id: '',
        cropId: old.cropId,
        kind: EntryKind.voided,
        date: '',
        recordedAt: '',
        supersedes: entryId,
        reason: reason,
      ),
    );
  }

  Future<String?> setFarmName(String name) =>
      _commit(_book.copyWith(farmName: name.trim()));

  /// Replaces the banned list. Each line is one substance; blank lines and
  /// repeats (ignoring case and spacing) are dropped. Past entries keep the
  /// matches stored in them when they were saved.
  Future<String?> setBannedList(List<String> lines, String source) {
    final seen = <String>{};
    final list = <String>[];
    for (final l in lines) {
      final t = l.trim();
      final k = normalizeName(t);
      if (k.length < 3 || !seen.add(k)) continue;
      list.add(t);
    }
    return _commit(
      _book.copyWith(bannedList: list, bannedListSource: source.trim()),
    );
  }

  /// Deletes the whole log on this phone, damaged or not. There is no copy
  /// anywhere else, so the caller must confirm first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    damagedData = null;
    _book = PondBook.empty;
    _saveError = null;
    notifyListeners();
  }
}
