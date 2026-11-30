import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';

import 'menu_repository.dart';

enum OrderType { dineIn, takeaway }

/// Satu Baris Order di keranjang.
class CartLine {
  const CartLine({required this.item, required this.qty});

  final MenuItem item;
  final int qty;

  CartLine withQty(int qty) => CartLine(item: item, qty: qty);
}

class CartState {
  const CartState({
    required this.lines,
    required this.orderType,
    required this.totals,
  });

  final List<CartLine> lines;
  final OrderType orderType;

  /// Selalu hasil [OrderCalculator] — UI tidak pernah menghitung uang sendiri (ADR-0003).
  final OrderTotals totals;

  bool get isEmpty => lines.isEmpty;
}

/// Keranjang order di layar kasir. Setiap perubahan menghitung ulang total lewat packages/core.
class CartCubit extends Cubit<CartState> {
  CartCubit({required OutletPricing pricing, OrderCalculator calculator = const OrderCalculator()})
      : _pricing = pricing,
        _calculator = calculator,
        super(CartState(
          lines: const [],
          orderType: OrderType.dineIn,
          totals: calculator.calculate(pricing: pricing, lines: const []),
        ));

  final OutletPricing _pricing;
  final OrderCalculator _calculator;

  void add(MenuItem item) {
    if (item.soldOut) return;
    final lines = [...state.lines];
    final index = lines.indexWhere((l) => l.item.id == item.id);
    if (index >= 0) {
      lines[index] = lines[index].withQty(lines[index].qty + 1);
    } else {
      lines.add(CartLine(item: item, qty: 1));
    }
    _emitWith(lines);
  }

  void increment(String itemId) {
    _emitWith([
      for (final l in state.lines) l.item.id == itemId ? l.withQty(l.qty + 1) : l,
    ]);
  }

  /// Mengurangi jumlah; baris dihapus bila jumlahnya menjadi 0.
  void decrement(String itemId) {
    _emitWith([
      for (final l in state.lines)
        if (l.item.id != itemId)
          l
        else if (l.qty > 1)
          l.withQty(l.qty - 1),
    ]);
  }

  void setOrderType(OrderType type) {
    emit(CartState(lines: state.lines, orderType: type, totals: state.totals));
  }

  void clear() => _emitWith(const []);

  void _emitWith(List<CartLine> lines) {
    final totals = _calculator.calculate(
      pricing: _pricing,
      lines: [
        for (final l in lines) OrderLineInput(name: l.item.name, unitPrice: l.item.price, qty: l.qty),
      ],
    );
    emit(CartState(lines: List.unmodifiable(lines), orderType: state.orderType, totals: totals));
  }
}
