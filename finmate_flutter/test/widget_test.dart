import 'package:flutter_test/flutter_test.dart';
import 'package:finmate/core/format.dart';
import 'package:finmate/core/receipt_parser.dart';

void main() {
  test('receipt parser extracts total and merchant', () {
    final r = parseReceipt('TOKO MAJU\nJl. Sudirman\nTotal: Rp 50.000\n2026-10-01');
    expect(r.total, 50000);
    expect(r.merchant, contains('TOKO'));
    expect(r.date, '2026-10-01');
  });

  test('amount parser handles USD', () {
    expect(parseAmount('Total \$12.34'), closeTo(12.34, 0.001));
  });

  test('amount input supports triliun/miliar/juta/ribu', () {
    expect(parseRupiahInput('1 triliun'), 1000000000000);
    expect(parseRupiahInput('900 miliar'), 900000000000);
    expect(parseRupiahInput('1,5 juta'), 1500000);
    expect(parseRupiahInput('250rb'), 250000);
    expect(parseRupiahInput('1.000.000.000.000'), 1000000000000);
    expect(parseRupiahInput('Rp 900.000.000.000'), 900000000000);
  });

  test('parses m-banking transfer screenshot', () {
    final r = parseReceipt('BCA mobile\nTransfer Berhasil\nKe Rekening\n'
        'BUDI SANTOSO\n1234567890\nNominal\nRp100.000\n'
        'Biaya Admin Rp2.500\nTotal Rp102.500\nSaldo Rp900.000\n'
        '03/11/2026');
    expect(r.total, 100000);
    expect(r.merchant, 'BUDI SANTOSO');
    expect(r.date, '2026-11-03');
    expect(r.type, 'expense');
  });
}
