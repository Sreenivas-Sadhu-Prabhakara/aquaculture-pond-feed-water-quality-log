import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/model.dart';

/// What opening the stored log found.
class LoadResult {
  const LoadResult.ok(this.book) : damaged = null;
  const LoadResult.damaged(this.damaged) : book = PondBook.empty;

  final PondBook book;

  /// The raw stored text when it could not be read. While this is set the
  /// app refuses to write, so the damaged text is never overwritten without
  /// the farmer choosing to.
  final String? damaged;
}

/// Reads and writes the whole log to the phone's own storage: one JSON
/// document under one key, through `shared_preferences`.
///
/// There is no server and no sync. Nothing in this class opens a socket.
class PondRepository {
  PondRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that would not hand over its storage. The app still runs,
  /// cannot keep anything, and says so.
  PondRepository.unavailable() : _prefs = null;

  static const String storageKey = 'openmsme.pondlog.v1';

  final SharedPreferences? _prefs;

  bool get isPersistent => _prefs != null;

  /// A missing log is a new, empty one. A present but empty, cut-off or
  /// unreadable one is reported as damaged — never opened as empty.
  LoadResult load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null) return const LoadResult.ok(PondBook.empty);
    try {
      return LoadResult.ok(PondBook.fromJson(jsonDecode(raw)));
    } on FormatException {
      return LoadResult.damaged(raw);
    } on TypeError {
      return LoadResult.damaged(raw);
    }
  }

  /// Writes the log. Returns false if the platform refused to store it.
  Future<bool> save(PondBook book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    return prefs.setString(storageKey, jsonEncode(book.toJson()));
  }

  Future<bool> clear() async => await _prefs?.remove(storageKey) ?? true;
}
