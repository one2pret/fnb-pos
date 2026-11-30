import 'rounding.dart';

/// Diskon untuk satu Baris Order atau seluruh Order.
sealed class Discount {
  const Discount();

  /// Besar potongan atas [base], tidak pernah melebihi [base].
  int amountOf(int base);
}

/// Diskon persen dalam basis poin (1000 = 10%).
final class PercentDiscount extends Discount {
  const PercentDiscount(this.bps) : assert(bps >= 0 && bps <= 10000);

  final int bps;

  @override
  int amountOf(int base) {
    final value = roundBps(base, bps);
    return value > base ? base : value;
  }
}

/// Diskon nominal dalam rupiah.
final class AmountDiscount extends Discount {
  const AmountDiscount(this.amount) : assert(amount >= 0);

  final int amount;

  @override
  int amountOf(int base) => amount > base ? base : amount;
}
