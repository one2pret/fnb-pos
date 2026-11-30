import 'calculation_exception.dart';
import 'discount.dart';
import 'outlet_pricing.dart';
import 'rounding.dart';

/// Modifier yang dipilih pada satu Baris Order; harganya ditambahkan per unit.
class ModifierInput {
  const ModifierInput({required this.name, required this.price});

  final String name;
  final int price;
}

/// Satu Baris Order yang akan dihitung.
class OrderLineInput {
  const OrderLineInput({
    required this.name,
    required this.unitPrice,
    required this.qty,
    this.modifiers = const [],
    this.lineDiscount,
  });

  final String name;

  /// Harga satuan Produk/Varian di Cabang ini (setelah harga per cabang diterapkan).
  final int unitPrice;
  final int qty;
  final List<ModifierInput> modifiers;
  final Discount? lineDiscount;
}

/// Hasil hitung per Baris Order. Dipakai untuk struk, laporan per produk, dan Split Bill.
class LineTotals {
  const LineTotals({
    required this.gross,
    required this.lineDiscount,
    required this.orderDiscountShare,
  });

  /// `(harga satuan + modifier) × qty`.
  final int gross;
  final int lineDiscount;

  /// Bagian Diskon Order yang dibebankan ke baris ini.
  final int orderDiscountShare;

  /// Nilai baris setelah semua diskon.
  int get net => gross - lineDiscount - orderDiscountShare;
}

/// Hasil hitung satu Order. Disimpan apa adanya di order saat dibayar,
/// bukan dihitung ulang belakangan.
class OrderTotals {
  const OrderTotals({
    required this.subtotal,
    required this.orderDiscount,
    required this.discountedSubtotal,
    required this.serviceCharge,
    required this.taxBase,
    required this.tax,
    required this.totalBeforeRounding,
    required this.rounding,
    required this.grandTotal,
    required this.lines,
  });

  final int subtotal;
  final int orderDiscount;
  final int discountedSubtotal;
  final int serviceCharge;
  final int taxBase;
  final int tax;
  final int totalBeforeRounding;

  /// Selisih Pembulatan, bisa negatif.
  final int rounding;
  final int grandTotal;
  final List<LineTotals> lines;
}

/// Menghitung total Order sesuai aturan di `test_vectors/README.md`.
class OrderCalculator {
  const OrderCalculator();

  OrderTotals calculate({
    required OutletPricing pricing,
    required List<OrderLineInput> lines,
    Discount? orderDiscount,
  }) {
    if (pricing.pricesIncludeTax && pricing.serviceChargeBps > 0) {
      throw const CalculationException('service_charge_not_supported_with_inclusive_tax');
    }

    final grosses = <int>[];
    final lineDiscounts = <int>[];
    final nets = <int>[];
    for (final line in lines) {
      if (line.qty <= 0) throw const CalculationException('qty_must_be_positive');
      final unit = line.unitPrice + line.modifiers.fold<int>(0, (sum, m) => sum + m.price);
      final gross = unit * line.qty;
      final discount = line.lineDiscount?.amountOf(gross) ?? 0;
      grosses.add(gross);
      lineDiscounts.add(discount);
      nets.add(gross - discount);
    }

    final subtotal = nets.fold<int>(0, (sum, n) => sum + n);
    final orderDiscountAmount = orderDiscount?.amountOf(subtotal) ?? 0;
    final shares = allocateProportionally(orderDiscountAmount, nets);
    final discountedSubtotal = subtotal - orderDiscountAmount;

    final int serviceCharge;
    final int taxBase;
    final int tax;
    final int totalBeforeRounding;
    if (pricing.pricesIncludeTax) {
      serviceCharge = 0;
      taxBase = roundDiv(discountedSubtotal * 10000, 10000 + pricing.taxBps);
      tax = discountedSubtotal - taxBase;
      totalBeforeRounding = discountedSubtotal;
    } else {
      serviceCharge = roundBps(discountedSubtotal, pricing.serviceChargeBps);
      taxBase = discountedSubtotal + (pricing.taxOnService ? serviceCharge : 0);
      tax = roundBps(taxBase, pricing.taxBps);
      totalBeforeRounding = discountedSubtotal + serviceCharge + tax;
    }

    final unit = pricing.roundingUnit;
    final grandTotal =
        unit > 0 ? ((totalBeforeRounding + unit ~/ 2) ~/ unit) * unit : totalBeforeRounding;

    return OrderTotals(
      subtotal: subtotal,
      orderDiscount: orderDiscountAmount,
      discountedSubtotal: discountedSubtotal,
      serviceCharge: serviceCharge,
      taxBase: taxBase,
      tax: tax,
      totalBeforeRounding: totalBeforeRounding,
      rounding: grandTotal - totalBeforeRounding,
      grandTotal: grandTotal,
      lines: [
        for (var i = 0; i < lines.length; i++)
          LineTotals(
            gross: grosses[i],
            lineDiscount: lineDiscounts[i],
            orderDiscountShare: shares[i],
          ),
      ],
    );
  }
}
