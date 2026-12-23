import 'calculation_exception.dart';

/// Hasil hitung kas saat Shift ditutup.
class ShiftCash {
  const ShiftCash({required this.expectedCash, required this.countedCash, required this.cashDifference});

  /// Kas yang seharusnya ada di laci menurut sistem.
  final int expectedCash;

  /// Kas yang dihitung kasir.
  final int countedCash;

  /// Selisih Kas: positif = lebih, negatif = kurang.
  final int cashDifference;
}

/// `expected = openingCash + cashSales`, `difference = countedCash - expected`.
/// [cashSales] = jumlah pembayaran tunai Shift itu setelah kembalian.
ShiftCash calculateShiftCash({required int openingCash, required int cashSales, required int countedCash}) {
  if (openingCash < 0 || cashSales < 0 || countedCash < 0) {
    throw const CalculationException('amount_must_not_be_negative');
  }
  final expected = openingCash + cashSales;
  return ShiftCash(expectedCash: expected, countedCash: countedCash, cashDifference: countedCash - expected);
}
