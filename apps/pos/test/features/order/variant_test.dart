import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/order/order_page.dart';
import 'package:fnb_pos/features/sales/order_rows.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:material_ui/material_ui.dart';

const regular = MenuVariant(id: 'v-reg', name: 'Regular', price: 18000);
const large = MenuVariant(id: 'v-lg', name: 'Large', price: 22000);
const kopiSusu = MenuItem(
  id: 'kopi-susu',
  categoryId: 'kopi',
  name: 'Es Kopi Susu',
  price: 15000,
  variants: [regular, large],
);
const pricing = OutletPricing(taxBps: 1000);

void main() {
  group('MenuItem bervarian', () {
    test('wajib tepat satu varian miliknya; Produk tanpa varian menolak varian', () {
      expect(kopiSusu.needsChoice, isTrue);
      expect(kopiSusu.lowestPrice, 18000);
      expect(kopiSusu.acceptsVariant(null), isFalse);
      expect(kopiSusu.acceptsVariant(large), isTrue);
      expect(kopiSusu.acceptsVariant(const MenuVariant(id: 'lain', name: 'X', price: 1)), isFalse);

      const teh = MenuItem(id: 'teh', categoryId: 'n', name: 'Teh', price: 5000);
      expect(teh.needsChoice, isFalse);
      expect(teh.acceptsVariant(null), isTrue);
      expect(teh.acceptsVariant(large), isFalse);
    });
  });

  group('keranjang', () {
    late CartCubit cart;
    setUp(() => cart = CartCubit(pricing: pricing));
    tearDown(() => cart.close());

    test('harga varian menggantikan harga dasar; varian berbeda = baris berbeda', () {
      cart
        ..add(kopiSusu, variant: large)
        ..add(kopiSusu, variant: large)
        ..add(kopiSusu, variant: regular);
      expect(cart.state.lines.map((l) => l.name), ['Es Kopi Susu (Large)', 'Es Kopi Susu (Regular)']);
      expect(cart.state.lines.map((l) => l.qty), [2, 1]);
      expect(cart.state.lines.map((l) => l.unitPrice), [22000, 18000]);
      expect(cart.state.totals.subtotal, 62000);
      expect(cart.state.lines.first.key, isNot(cart.state.lines.last.key));
    });

    test('Produk bervarian tanpa varian ditolak', () {
      expect(() => cart.add(kopiSusu), throwsArgumentError);
      expect(cart.state.isEmpty, isTrue);
    });

    test('baris order menyimpan variant_id, nama dengan varian, dan harga varian', () {
      cart.add(kopiSusu, variant: large);
      var n = 0;
      final rows = rowsForPaidOrder(
        order: PaidOrder(
          lines: cart.state.lines,
          orderType: OrderType.takeaway,
          pricing: pricing,
          totals: cart.state.totals,
          tendered: 30000,
        ),
        orderId: 'o1',
        receiptNo: 'R1',
        tenantId: 't',
        outletId: 'cab',
        deviceId: 'd',
        shiftId: 's',
        now: DateTime.utc(2026, 12, 25, 3),
        newId: () => 'id${++n}',
      );
      final line = rows.firstWhere((r) => r.table == 'order_lines').values;
      expect(line['product_id'], 'kopi-susu');
      expect(line['variant_id'], 'v-lg');
      expect(line['name'], 'Es Kopi Susu (Large)');
      expect(line['unit_price'], 22000);
    });
  });

  testWidgets('kasir wajib memilih varian sebelum Produk masuk keranjang', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider(
        create: (_) => CartCubit(pricing: pricing),
        child: const OrderPage(
          outletName: 'Warung A',
          cashierName: 'Rina',
          menuRepository: InMemoryMenuRepository(Menu(
            categories: [MenuCategory(id: 'kopi', name: 'Kopi')],
            items: [kopiSusu],
          )),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('dari 18.000'), findsOneWidget);

    await tester.tap(find.byKey(const Key('menu-kopi-susu')));
    await tester.pumpAndSettle();
    expect(find.text('Varian (wajib)'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('modifier-confirm'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('variant-option-v-lg')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modifier-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Es Kopi Susu (Large)'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('total-Subtotal'))).data, '22.000');
  });
}
