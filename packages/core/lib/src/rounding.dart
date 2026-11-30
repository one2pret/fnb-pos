/// `x × bps / 10000`, dibulatkan setengah ke atas. Hanya untuk nilai >= 0.
int roundBps(int x, int bps) => (x * bps + 5000) ~/ 10000;

/// `numerator / denominator`, dibulatkan setengah ke atas. Hanya untuk nilai >= 0.
int roundDiv(int numerator, int denominator) =>
    (2 * numerator + denominator) ~/ (2 * denominator);

/// Membagi [amount] sebanding [weights] dengan metode sisa terbesar.
/// Jumlah hasil selalu tepat [amount]; bila sisa sama, indeks lebih awal didahulukan.
List<int> allocateProportionally(int amount, List<int> weights) {
  final total = weights.fold<int>(0, (a, w) => a + w);
  if (amount == 0 || total == 0) return List<int>.filled(weights.length, 0);

  final shares = [for (final w in weights) (amount * w) ~/ total];
  final order = List<int>.generate(weights.length, (i) => i)
    ..sort((a, b) {
      final byRemainder = ((amount * weights[b]) % total).compareTo((amount * weights[a]) % total);
      return byRemainder != 0 ? byRemainder : a.compareTo(b);
    });

  var left = amount - shares.fold<int>(0, (a, s) => a + s);
  for (final i in order) {
    if (left == 0) break;
    shares[i] += 1;
    left -= 1;
  }
  return shares;
}
