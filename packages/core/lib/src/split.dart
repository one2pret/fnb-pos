import 'calculation_exception.dart';

/// Membagi [total] rata ke [parts] tagihan. Sisa rupiah ditambahkan satu per satu
/// ke bagian paling awal, sehingga jumlah bagian selalu sama dengan [total].
List<int> splitEqually(int total, int parts) {
  if (parts <= 0) throw const CalculationException('parts_must_be_positive');
  final base = total ~/ parts;
  final remainder = total - base * parts;
  return [for (var i = 0; i < parts; i++) base + (i < remainder ? 1 : 0)];
}
