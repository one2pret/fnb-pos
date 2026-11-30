import 'package:fnb_core/fnb_core.dart';
import 'package:test/test.dart';

void main() {
  test('format rupiah dengan pemisah ribuan titik', () {
    expect(formatRupiah(0), '0');
    expect(formatRupiah(10), '10');
    expect(formatRupiah(500), '500');
    expect(formatRupiah(2900), '2.900');
    expect(formatRupiah(67000), '67.000');
    expect(formatRupiah(1395000), '1.395.000');
    expect(formatRupiah(1000000000), '1.000.000.000');
  });

  test('simbol Rp dan nilai negatif', () {
    expect(formatRupiah(67000, symbol: true), 'Rp67.000');
    expect(formatRupiah(-3000), '-3.000');
    expect(formatRupiah(-3000, symbol: true), '-Rp3.000');
  });
}
