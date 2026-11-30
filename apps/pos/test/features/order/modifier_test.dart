import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';

const level5 = ModifierOption(id: 'lv5', name: 'Level 5', price: 0);
const level1 = ModifierOption(id: 'lv1', name: 'Level 1', price: 0);
const extraKeju = ModifierOption(id: 'keju', name: 'Extra Keju', price: 5000);
const telur = ModifierOption(id: 'telur', name: 'Telur', price: 4000);

const levelPedas = ModifierGroup(
  id: 'level',
  name: 'Level pedas',
  options: [level1, level5],
  minSelect: 1,
  maxSelect: 1,
);
const tambahan = ModifierGroup(
  id: 'tambahan',
  name: 'Tambahan',
  options: [extraKeju, telur],
  maxSelect: 2,
);

const ayamGeprek = MenuItem(
  id: 'ag',
  categoryId: 'm',
  name: 'Ayam Geprek',
  price: 20000,
  modifierGroups: [levelPedas, tambahan],
);

// Sama dengan settings test vector "modifier ditambahkan per unit".
const vectorPricing = OutletPricing(taxBps: 1000, serviceChargeBps: 0, taxOnService: true, roundingUnit: 0);

void main() {
  group('ModifierGroup', () {
    test('grup wajib butuh minimal satu pilihan', () {
      expect(levelPedas.isSatisfiedBy({}), isFalse);
      expect(levelPedas.isSatisfiedBy({'lv5'}), isTrue);
    });

    test('grup opsional boleh kosong tapi tidak boleh melebihi batas', () {
      expect(tambahan.isSatisfiedBy({}), isTrue);
      expect(tambahan.isSatisfiedBy({'keju', 'telur'}), isTrue);
      expect(tambahan.isSatisfiedBy({'keju', 'telur', 'lain'}), isFalse);
    });

    test('pilihan wajib dari opsi milik grup itu sendiri', () {
      expect(levelPedas.isSatisfiedBy({'keju'}), isFalse);
    });

    test('item punya modifier hanya jika ada grup', () {
      expect(ayamGeprek.hasModifiers, isTrue);
      expect(const MenuItem(id: 'x', categoryId: 'm', name: 'X', price: 1).hasModifiers, isFalse);
    });
  });

  group('CartCubit dengan modifier', () {
    late CartCubit cart;
    setUp(() => cart = CartCubit(pricing: vectorPricing));
    tearDown(() => cart.close());

    test('Ayam Geprek ×2 + Level 5 + Extra Keju = Rp55.000 sesuai test vector', () {
      cart
        ..add(ayamGeprek, modifiers: [level5, extraKeju])
        ..add(ayamGeprek, modifiers: [level5, extraKeju]);
      final t = cart.state.totals;
      expect(cart.state.lines.single.qty, 2);
      expect(t.subtotal, 50000);
      expect(t.tax, 5000);
      expect(t.grandTotal, 55000);
      expect(t.lines.single.gross, 50000);
    });

    test('urutan memilih modifier tidak membuat baris baru', () {
      cart
        ..add(ayamGeprek, modifiers: [level5, extraKeju])
        ..add(ayamGeprek, modifiers: [extraKeju, level5]);
      expect(cart.state.lines.length, 1);
      expect(cart.state.lines.single.qty, 2);
    });

    test('modifier berbeda menjadi baris terpisah', () {
      cart
        ..add(ayamGeprek, modifiers: [level5])
        ..add(ayamGeprek, modifiers: [level1]);
      expect(cart.state.lines.length, 2);
      expect(cart.state.lines.map((l) => l.key).toSet().length, 2);
    });

    test('tambah/kurangi memakai kunci baris, bukan id produk', () {
      cart
        ..add(ayamGeprek, modifiers: [level5])
        ..add(ayamGeprek, modifiers: [level1]);
      final keyLevel5 = cart.state.lines.first.key;
      cart.increment(keyLevel5);
      expect(cart.state.lines.first.qty, 2);
      expect(cart.state.lines.last.qty, 1);
      cart
        ..decrement(keyLevel5)
        ..decrement(keyLevel5);
      expect(cart.state.lines.length, 1);
      expect(cart.state.lines.single.modifiers.single.id, 'lv1');
    });

    test('item tanpa modifier tetap memakai id produk sebagai kunci', () {
      const esTeh = MenuItem(id: 'et', categoryId: 'n', name: 'Es Teh', price: 8000);
      cart.add(esTeh);
      expect(cart.state.lines.single.key, 'et');
    });

    test('pilihan yang tidak memenuhi aturan grup ditolak', () {
      expect(() => cart.add(ayamGeprek), throwsArgumentError);
      expect(() => cart.add(ayamGeprek, modifiers: [level5, level1]), throwsArgumentError);
      expect(cart.state.isEmpty, isTrue);
    });
  });
}
