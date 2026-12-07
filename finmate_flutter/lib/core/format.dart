import 'package:intl/intl.dart';

// Largest amount accepted by the backend (numeric(20,2) with a friendly cap).
const double maxRupiahInput = 1000000000000000; // 1 kuadriliun

// Formats numbers as Rupiah, keeping decimals only when present.
String formatRupiah(num value) {
  final hasFraction = value != value.roundToDouble();
  final formatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: hasFraction ? 2 : 0,
  );
  return formatter.format(value);
}

// Indonesian magnitude suffixes, e.g. "900 miliar", "1,5 juta", "250rb".
const _magnitudeSuffixes = <String, double>{
  'triliun': 1e12,
  'trilyun': 1e12,
  'miliar': 1e9,
  'milyar': 1e9,
  'juta': 1e6,
  'ribu': 1e3,
  'jt': 1e6,
  'rb': 1e3,
  't': 1e12,
  'm': 1e9,
  'k': 1e3,
};

final _suffixRx = RegExp(
  r'(triliun|trilyun|miliar|milyar|juta|ribu|jt|rb|t|m|k)\s*$',
);

// Accepts Indonesian input such as "500.000", "Rp 1.250.000", "6,78",
// "1.000.000.000.000", "900 miliar", "1 triliun", or "1,5jt".
double? parseRupiahInput(String input) {
  var text = input.toLowerCase().trim();
  if (text.isEmpty) return null;
  text = text.replaceAll('rupiah', '').replaceAll('rp', '').trim();

  // Split an optional magnitude word ("miliar", "juta", "rb", ...).
  var multiplier = 1.0;
  final suffix = _suffixRx.firstMatch(text);
  if (suffix != null) {
    final word = suffix.group(1)!;
    final before = text.substring(0, suffix.start);
    // Single-letter suffixes (t/m/k) only count when attached to a number,
    // so a stray "m" in other text doesn't change the value.
    final attached = RegExp(r'[\d.,]\s*$').hasMatch(before);
    if (word.length > 1 || attached) {
      multiplier = _magnitudeSuffixes[word] ?? 1.0;
      text = before.trim();
    }
  }
  if (text.isEmpty) return null;

  var value = text.replaceAll(RegExp(r'[^0-9.,-]'), '');
  if (value.isEmpty) return null;
  final hasDot = value.contains('.');
  final hasComma = value.contains(',');
  if (hasDot && hasComma) {
    if (value.lastIndexOf(',') > value.lastIndexOf('.')) {
      value = value.replaceAll('.', '').replaceAll(',', '.');
    } else {
      value = value.replaceAll(',', '');
    }
  } else if (hasComma) {
    value = value.replaceAll(',', '.');
  } else if (hasDot) {
    final parts = value.split('.');
    if (parts.length > 2 || (parts.length == 2 && parts.last.length == 3)) {
      value = value.replaceAll('.', '');
    }
  }
  final parsed = double.tryParse(value);
  if (parsed == null) return null;
  return parsed * multiplier;
}

// Plain input text for an existing rupiah amount (no thousand separators).
String rupiahInputText(num value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();
