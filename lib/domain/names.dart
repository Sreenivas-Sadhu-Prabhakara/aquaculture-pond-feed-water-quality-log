/// Matching names that a person types more than one way.
///
/// "Pond 1", "pond-1" and "POND1" are one pond; "Chloramphenicol" and
/// "chloramphenicol " are one substance. Every comparison in the app goes
/// through [normalizeName] so that one thing typed two ways never silently
/// becomes two things.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Lower case, letters and digits only.
String normalizeName(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Whether two typed names are the same thing once case, spaces and
/// punctuation are ignored.
bool sameName(String a, String b) {
  final x = normalizeName(a);
  return x.isNotEmpty && x == normalizeName(b);
}

/// Levenshtein edit distance, for "looks like" warnings on spellings.
int editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      final del = prev[j] + 1;
      final ins = cur[j - 1] + 1;
      final sub = prev[j - 1] + cost;
      cur[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
    }
    prev = cur;
  }
  return prev[b.length];
}
