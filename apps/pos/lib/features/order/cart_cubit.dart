import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';

import 'menu_repository.dart';

enum OrderType { dineIn, takeaway }

/// Satu Baris Order di keranjang.
class CartLine {
  const CartLine({required this.item, required this.qty, this.modifiers = const [], this.variant});

  final MenuItem item;
  final int qty;
  final List<ModifierOption> modifiers;

  /// Varian terpilih; wajib bila Produk punya varian, null bila tidak.
  final MenuVariant? variant;

  /// Nama yang dicetak dan disimpan di Baris Order, mis. "Es Kopi Susu (Large)".
  String get name => variant == null ? item.name : '${item.name} (${variant!.name})';

  /// Harga satuan sebelum modifier: harga varian bila ada, selain itu harga Produk.
  int get unitPrice => variant?.price ?? item.price;

  /// Identitas baris: produk yang sama dengan varian/modifier berbeda = baris berbeda.
  /// Tanpa varian dan modifier, kuncinya sama dengan id produk.
  String get key {
    final v = variant;
    final base = v == null ? item.id : '${item.id}@${v.id}';
    if (modifiers.isEmpty) return base;
    final ids = modifiers.map((m) => m.id).toList()..sort();
    return '$base|${ids.join(',')}';
  }

  CartLine withQty(int qty) => CartLine(item: item, qty: qty, modifiers: modifiers, variant: variant);
}

class CartState {
  const CartState({
    required this.lines,
    required this.orderType,
    required this.totals,
    required this.pricing,
  });

  final List<CartLine> lines;
  final OrderType orderType;

  /// Selalu hasil [OrderCalculator] — UI tidak pernah menghitung uang sendiri (ADR-0003).
  final OrderTotals totals;

  /// Pengaturan hitung yang menghasilkan [totals]; disalin ke Order saat disimpan.
  final OutletPricing pricing;

  bool get isEmpty => lines.isEmpty;
}

/// Keranjang order di layar kasir. Setiap perubahan menghitung ulang total lewat packages/core.
class CartCubit extends Cubit<CartState> {
  /// [pricingUpdates]: pengaturan Cabang terbaru dari sinkron. Keranjang berjalan dihitung ulang;
  /// Order yang sudah di layar bayar tidak berubah karena memakai [CartState] saat dibuka.
  CartCubit({
    required OutletPricing pricing,
    Stream<OutletPricing>? pricingUpdates,
    OrderCalculator calculator = const OrderCalculator(),
  })  : _pricing = pricing,
        _calculator = calculator,
        super(CartState(
          lines: const [],
          orderType: OrderType.dineIn,
          totals: calculator.calculate(pricing: pricing, lines: const []),
          pricing: pricing,
        )) {
    _updates = pricingUpdates?.listen(
      (next) {
        _pricing = next;
        _emitWith(state.lines);
      },
      // Gagal dibaca: tetap memakai pengaturan terakhir yang diketahui.
      onError: (Object _) {},
    );
  }

  OutletPricing _pricing;
  StreamSubscription<OutletPricing>? _updates;

  @override
  Future<void> close() async {
    await _updates?.cancel();
    return super.close();
  }

  final OrderCalculator _calculator;

  /// Menambah satu unit. Melempar [ArgumentError] bila [modifiers] tidak memenuhi
  /// aturan grup modifier Produk (mis. level pedas wajib belum dipilih), atau bila
  /// [variant] tidak sah (Produk bervarian wajib memakai tepat satu variannya).
  void add(MenuItem item, {List<ModifierOption> modifiers = const [], MenuVariant? variant}) {
    if (item.soldOut) return;
    if (!item.acceptsVariant(variant)) {
      throw ArgumentError('Varian tidak sah untuk ${item.name}');
    }
    if (!item.acceptsSelection({for (final m in modifiers) m.id})) {
      throw ArgumentError('Pilihan modifier tidak memenuhi aturan grup untuk ${item.name}');
    }
    final line = CartLine(item: item, qty: 1, modifiers: List.unmodifiable(modifiers), variant: variant);
    final lines = [...state.lines];
    final index = lines.indexWhere((l) => l.key == line.key);
    if (index >= 0) {
      lines[index] = lines[index].withQty(lines[index].qty + 1);
    } else {
      lines.add(line);
    }
    _emitWith(lines);
  }

  /// [lineKey] = [CartLine.key].
  void increment(String lineKey) {
    _emitWith([
      for (final l in state.lines) l.key == lineKey ? l.withQty(l.qty + 1) : l,
    ]);
  }

  /// Mengurangi jumlah; baris dihapus bila jumlahnya menjadi 0.
  void decrement(String lineKey) {
    _emitWith([
      for (final l in state.lines)
        if (l.key != lineKey)
          l
        else if (l.qty > 1)
          l.withQty(l.qty - 1),
    ]);
  }

  void setOrderType(OrderType type) {
    emit(CartState(lines: state.lines, orderType: type, totals: state.totals, pricing: state.pricing));
  }

  void clear() => _emitWith(const []);

  void _emitWith(List<CartLine> lines) {
    final totals = _calculator.calculate(
      pricing: _pricing,
      lines: [
        for (final l in lines) OrderLineInput(
            name: l.name,
            unitPrice: l.unitPrice,
            qty: l.qty,
            modifiers: [for (final m in l.modifiers) ModifierInput(name: m.name, price: m.price)],
          ),
      ],
    );
    emit(CartState(
      lines: List.unmodifiable(lines),
      orderType: state.orderType,
      totals: totals,
      pricing: _pricing,
    ));
  }
}
