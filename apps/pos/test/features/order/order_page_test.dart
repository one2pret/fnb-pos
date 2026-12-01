import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/order/order_page.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpOrderPage(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MaterialApp(
    home: BlocProvider(
      create: (_) => CartCubit(pricing: sampleOutletPricing),
      child: const OrderPage(
        outletName: sampleOutletName,
        cashierName: 'Rina',
        menuRepository: InMemoryMenuRepository(sampleMenu),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  modifierTests();
  paymentNavigationTests();
  testWidgets('kasir mengetuk menu dan total mengikuti OrderCalculator', (tester) async {
    await pumpOrderPage(tester);
    expect(find.text('Ketuk menu untuk menambahkan'), findsOneWidget);

    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.tap(find.byKey(const Key('category-non-kopi')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu-es-teh')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cart-qty-nasi-goreng')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('cart-qty-nasi-goreng'))).data, '2');
    expect(tester.widget<Text>(find.byKey(const Key('cart-gross-nasi-goreng'))).data, '50.000');
    expect(tester.widget<Text>(find.byKey(const Key('total-Subtotal'))).data, '58.000');
    expect(tester.widget<Text>(find.byKey(const Key('total-Service'))).data, '2.900');
    expect(tester.widget<Text>(find.byKey(const Key('total-PB1'))).data, '6.090');
    expect(tester.widget<Text>(find.byKey(const Key('total-Pembulatan'))).data, '10');
    expect(find.text('Rp67.000'), findsOneWidget);
  });

  testWidgets('menu habis tidak masuk keranjang dan tombol bayar nonaktif saat kosong', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('category-camilan')));
    await tester.pumpAndSettle();
    expect(find.text('Habis'), findsOneWidget);

    await tester.tap(find.byKey(const Key('menu-croissant')));
    await tester.pumpAndSettle();
    expect(find.text('Ketuk menu untuk menambahkan'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('pay-button'))).onPressed, isNull);
  });

  testWidgets('tombol kurangi menghapus baris saat jumlah nol', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cart-qty-mie-ayam')), findsOneWidget);

    await tester.tap(find.byKey(const Key('cart-dec-mie-ayam')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cart-qty-mie-ayam')), findsNothing);
    expect(find.text('Rp0'), findsOneWidget);
  });
}

void modifierTests() {
  testWidgets('Ayam Geprek membuka dialog; tombol Tambah aktif setelah level pedas dipilih', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('menu-ayam-geprek')));
    await tester.pumpAndSettle();

    expect(find.text('Level pedas (wajib)'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('modifier-confirm'))).onPressed, isNull);
    expect(find.byKey(const Key('cart-qty-ayam-geprek')), findsNothing);

    await tester.tap(find.byKey(const Key('modifier-option-pedas')));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byKey(const Key('modifier-confirm'))).onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('modifier-option-telur')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modifier-confirm')));
    await tester.pumpAndSettle();

    // 20.000 + Telur 4.000 = 24.000 → service 1.200, PB1 2.520, dibulatkan Rp27.700.
    expect(find.text('Level pedas (wajib)'), findsNothing);
    expect(find.textContaining('Pedas'), findsWidgets);
    expect(tester.widget<Text>(find.byKey(const Key('total-Subtotal'))).data, '24.000');
    expect(find.text('Rp27.700'), findsOneWidget);
  });

  testWidgets('batal di dialog tidak menambah apa pun', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('menu-ayam-geprek')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('modifier-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('Ketuk menu untuk menambahkan'), findsOneWidget);
  });

  testWidgets('menu tanpa modifier langsung masuk keranjang', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cart-qty-mie-ayam')), findsOneWidget);
  });
}

void paymentNavigationTests() {
  testWidgets('tombol Bayar membuka layar bayar tunai dengan total yang sama', (tester) async {
    await pumpOrderPage(tester);
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay-button')));
    await tester.pumpAndSettle();
    // Mie Ayam Rp15.000 + service 5% (750) + PB1 10% (1.575) = 17.325, dibulatkan Rp100 → Rp17.300.
    expect(find.text('Bayar Tunai'), findsOneWidget);
    expect(find.text('Rp17.300'), findsWidgets);
  });
}
