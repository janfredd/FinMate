import 'package:intl/intl.dart';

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

// Accepts Indonesian input such as "500.000", "Rp 1.250.000", "6,78", or 50000.
double? parseRupiahInput(String input) {
  var value = input.toLowerCase().replaceAll('rp', '').replaceAll(' ', '');
  value = value.replaceAll(RegExp(r'[^0-9.,-]'), '');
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
  return parsed;
}

// Plain input text for an existing rupiah amount (no thousand separators).
String rupiahInputText(num value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString();
