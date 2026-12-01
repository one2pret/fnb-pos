import 'package:fnb_core/fnb_core.dart';
import 'package:test/test.dart';

void main() {
  group('calculateCashChange', () {
    test('uang pas, kembalian nol', () {
      final r = calculateCashChange(amountDue: 27700, amountReceived: 27700);
      expect(r.change, 0);
      expect(r.isSufficient, isTrue);
    });

    test('kembalian dihitung dari selisih', () {
      final r = calculateCashChange(amountDue: 27700, amountReceived: 50000);
      expect(r.change, 22300);
    });

    test('uang kurang menghasilkan change negatif, bukan error', () {
      final r = calculateCashChange(amountDue: 27700, amountReceived: 20000);
      expect(r.change, -7700);
      expect(r.isSufficient, isFalse);
    });

    test('nilai negatif ditolak', () {
      expect(() => calculateCashChange(amountDue: -1, amountReceived: 0), throwsA(isA<CalculationException>()));
      expect(() => calculateCashChange(amountDue: 0, amountReceived: -1), throwsA(isA<CalculationException>()));
    });
  });

  group('suggestCashReceived', () {
    test('menyertakan uang pas dan pecahan lebih besar berikutnya', () {
      expect(suggestCashReceived(27700), [27700, 30000, 50000, 100000]);
    });

    test('kelipatan pecahan persis tidak diduplikasi', () {
      expect(suggestCashReceived(50000), [50000, 100000]);
    });

    test('nol tetap menyertakan uang pas', () {
      expect(suggestCashReceived(0), [0, 5000, 10000, 50000]);
    });
  });
}
