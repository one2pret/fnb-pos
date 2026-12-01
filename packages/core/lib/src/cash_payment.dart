import 'calculation_exception.dart';

/// Hasil hitung kembalian tunai. [change] negatif berarti uang yang diterima
/// masih kurang dari [amountDue].
class CashChange {
  const CashChange({required this.amountDue, required this.amountReceived, required this.change});

  final int amountDue;
  final int amountReceived;
  final int change;

  bool get isSufficient => change >= 0;
}

/// Menghitung kembalian tunai: `change = amountReceived - amountDue`.
/// Keduanya harus rupiah bulat ≥ 0, selain itu error `amount_must_not_be_negative`.
CashChange calculateCashChange({required int amountDue, required int amountReceived}) {
  if (amountDue < 0 || amountReceived < 0) {
    throw const CalculationException('amount_must_not_be_negative');
  }
  return CashChange(amountDue: amountDue, amountReceived: amountReceived, change: amountReceived - amountDue);
}

/// Satuan pembulatan untuk saran uang diterima — nominal lembaran besar yang wajar
/// diberikan pelanggan, bukan tiap pecahan di [commonCashDenominations].
const List<int> _suggestionRoundingUnits = [5000, 10000, 50000, 100000];

/// Saran nominal uang diterima: [amountDue] itu sendiri (uang pas), lalu [amountDue]
/// dibulatkan ke atas ke lembaran besar berikutnya (maksimal 4 saran, tanpa duplikat).
List<int> suggestCashReceived(int amountDue) {
  if (amountDue < 0) throw const CalculationException('amount_must_not_be_negative');
  final suggestions = <int>{amountDue};
  for (final unit in _suggestionRoundingUnits) {
    if (suggestions.length >= 4) break;
    var roundedUp = ((amountDue + unit - 1) ~/ unit) * unit;
    // Kasus degenerate: ceil(0 / unit) = 0, tidak berguna sebagai saran "lembaran berikutnya".
    if (amountDue == 0) roundedUp += unit;
    if (roundedUp > amountDue) suggestions.add(roundedUp);
  }
  final sorted = suggestions.toList()..sort();
  return sorted.take(4).toList();
}
