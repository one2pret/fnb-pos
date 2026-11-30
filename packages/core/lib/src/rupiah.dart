/// Format rupiah Indonesia: titik sebagai pemisah ribuan, tanpa desimal.
/// `formatRupiah(67000)` → `67.000`; `formatRupiah(67000, symbol: true)` → `Rp67.000`;
/// negatif memakai tanda minus: `-3.000`.
String formatRupiah(int amount, {bool symbol = false}) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  final sign = amount < 0 ? '-' : '';
  return '$sign${symbol ? 'Rp' : ''}$buffer';
}
