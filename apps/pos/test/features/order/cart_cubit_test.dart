import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';

const nasiGoreng = MenuItem(id: 'ng', categoryId: 'm', name: 'Nasi Goreng', price: 25000);
const esTeh = MenuItem(id: 'et', categoryId: 'n', name: 'Es Teh Manis', price: 8000);
const croissant = MenuItem(id: 'cr', categoryId: 'c', name: 'Croissant', price: 20000, soldOut: true);

// Sama dengan test vector "pembulatan Rp100 naik" di packages/core/test_vectors/order_totals.json.
const pricing = OutletPricing(taxBps: 1000, serviceChargeBps: 500, taxOnService: true, roundingUnit: 100);

void main() {
  late CartCubit cart;

  setUp(() => cart = CartCubit(pricing: pricing));
  tearDown(() => cart.close());

  test('keranjang kosong bertotal nol dan dine-in', () {
    expect(cart.state.isEmpty, isTrue);
    expect(cart.state.totals.grandTotal, 0);
    expect(cart.state.orderType, OrderType.dineIn);
  });

  test('Nasi Goreng ×2 + Es Teh ×1 = Rp67.000 sesuai test vector', () {
    cart
      ..add(nasiGoreng)
      ..add(nasiGoreng)
      ..add(esTeh);
    final t = cart.state.totals;
    expect(cart.state.lines.map((l) => l.qty), [2, 1]);
    expect(t.subtotal, 58000);
    expect(t.serviceCharge, 2900);
    expect(t.tax, 6090);
    expect(t.rounding, 10);
    expect(t.grandTotal, 67000);
    expect(t.lines.map((l) => l.gross), [50000, 8000]);
  });

  test('menu habis tidak bisa ditambahkan', () {
    cart.add(croissant);
    expect(cart.state.isEmpty, isTrue);
  });

  test('tambah dan kurangi jumlah; baris hilang saat jumlah nol', () {
    cart
      ..add(esTeh)
      ..increment('et');
    expect(cart.state.lines.single.qty, 2);
    cart
      ..decrement('et')
      ..decrement('et');
    expect(cart.state.isEmpty, isTrue);
    expect(cart.state.totals.grandTotal, 0);
  });

  test('ganti tipe order tidak mengubah isi keranjang', () {
    cart
      ..add(esTeh)
      ..setOrderType(OrderType.takeaway);
    expect(cart.state.orderType, OrderType.takeaway);
    expect(cart.state.lines.single.item.id, 'et');
  });

  test('kosongkan keranjang', () {
    cart
      ..add(nasiGoreng)
      ..clear();
    expect(cart.state.isEmpty, isTrue);
  });

  test('pajak Cabang berubah saat keranjang berisi: dihitung ulang, salinan lama tidak berubah', () async {
    final updates = StreamController<OutletPricing>(sync: true);
    final c = CartCubit(pricing: const OutletPricing(taxBps: 1000), pricingUpdates: updates.stream)..add(nasiGoreng);
    final before = c.state;
    expect(before.totals.grandTotal, 27500);

    updates.add(const OutletPricing(taxBps: 1000, serviceChargeBps: 1000, taxOnService: false));
    expect(c.state.lines.single.item.id, nasiGoreng.id);
    expect(c.state.totals.grandTotal, 30000);
    expect(c.state.pricing.serviceChargeBps, 1000);
    // Layar bayar memakai state saat dibuka: angka dan pengaturannya tetap sepasang.
    expect([before.totals.grandTotal, before.pricing.serviceChargeBps], [27500, 0]);

    updates.addError(Exception('database sibuk'));
    expect(c.state.totals.grandTotal, 30000);
    await c.close();
    expect(updates.hasListener, isFalse);
    await updates.close();
  });
}
