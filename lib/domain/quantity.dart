/// Exact fixed-point quantities: a value is held as an integer count of
/// 1/10^scale of its unit (feed in grams = kg at scale 3, pH in hundredths =
/// scale 2). No binary floating point is ever used for a logged quantity.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

final RegExp _number = RegExp(r'^(\d*)(?:\.(\d*))?$');

/// Parses typed text such as `12`, `12.5`, `1,250.75` into integer units of
/// 1/10^[scale]. Returns `null` for anything that is not a plain non-negative
/// decimal, and — deliberately — for more decimal places than [scale] allows:
/// the typed value is refused, never silently rounded.
int? parseFixed(String text, int scale) {
  final s = text.trim().replaceAll(',', '').replaceAll(' ', '');
  final m = _number.firstMatch(s);
  if (m == null) return null;
  final whole = m.group(1)!;
  final frac = m.group(2) ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  if (frac.length > scale) return null;
  if (whole.length > 12) return null;
  final w = whole.isEmpty ? 0 : int.parse(whole);
  final f = frac.isEmpty ? 0 : int.parse(frac.padRight(scale, '0'));
  var factor = 1;
  for (var i = 0; i < scale; i++) {
    factor *= 10;
  }
  return w * factor + f;
}

/// The plain decimal for [units] at [scale], trailing zeros dropped:
/// `formatFixed(12500, 3)` is `12.5`.
String formatFixed(int units, int scale) {
  final neg = units < 0;
  final digits = units.abs().toString().padLeft(scale + 1, '0');
  final whole = scale == 0
      ? digits
      : digits.substring(0, digits.length - scale);
  var frac = scale == 0 ? '' : digits.substring(digits.length - scale);
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  return '${neg ? '-' : ''}$whole${frac.isEmpty ? '' : '.$frac'}';
}
