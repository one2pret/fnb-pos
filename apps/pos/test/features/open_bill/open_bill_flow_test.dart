import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/open_bill/open_bill.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/order/order_page.dart';
import 'package:fnb_pos/features/sales/close_shift_page.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:material_ui/material_ui.dart';

InMemorySalesRepository _salesWithTables() => InMemorySalesRepository(
      shift: OpenShift(id: 'shift-1', cashierId: 'u-1', openingCash: 0, openedAt: DateTime(2026, 12, 31, 8)),
    )..tables = const [
        DiningTable(id: 't-1', name: 'Meja 1'),
        DiningTable(id: 't-2', name: 'Meja 2'),
      ];

Future<void> _pump(
  WidgetTester tester,
  InMemorySalesRepository sales, {
  Size size = const Size(1280, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: BlocProvider(
      create: (_) => CartCubit(pricing: sampleOutletPricing),
      child: OrderPage(
        outletName: sampleOutletName,
        cashierName: 'Rina',
        menuRepository: const InMemoryMenuRepository(sampleMenu),
        sales: sales,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Snackbar menutupi tombol di bawah keranjang; tunggu sampai hilang sebelum mengetuk lagi.
Future<void> _waitSnack(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String _label(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('simpan bill di meja, buka lagi, tambah pesanan, lalu bayar', (tester) async {
    final sales = _salesWithTables();
    await _pump(tester, sales);
    expect(_label(tester, 'tables-button-label'), 'Meja');

    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'bill-target-label'), 'Pilih meja');

    // Belum pilih meja: Simpan bill membuka denah dulu.
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    expect(find.text('Pilih meja'), findsWidgets);
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();

    expect(find.text('Bill Meja 1 disimpan.'), findsOneWidget);
    expect(find.text('Ketuk menu untuk menambahkan'), findsOneWidget, reason: 'keranjang kosong untuk order berikutnya');
    expect(_label(tester, 'tables-button-label'), 'Meja (1)');
    await _waitSnack(tester);

    // Buka bill dari denah: meja terisi menampilkan totalnya.
    await tester.tap(find.byKey(const Key('tables-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('table-total-t-1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'bill-target-label'), 'Meja 1 · bill tersimpan');
    expect(find.byKey(const Key('cart-qty-mie-ayam')), findsOneWidget);

    // Tambah pesanan lalu simpan perubahan.
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    await _waitSnack(tester);
    var bills = await sales.watchOpenBills().first;
    expect(bills.single.itemCount, 2);

    // Bayar bill.
    await tester.tap(find.byKey(const Key('tables-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pay-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);

    final paid = sales.orders.single;
    expect(paid.lines.single.qty, 2);
    expect(paid.target?.diningTableId, 't-1');
    expect(paid.openBillId, bills.single.id);
    bills = await sales.watchOpenBills().first;
    expect(bills, isEmpty, reason: 'bill lunas hilang dari denah');
  });

  testWidgets('meja terisi tidak bisa dipakai order baru di keranjang; bill bisa diberi nama', (tester) async {
    final sales = _salesWithTables();
    await _pump(tester, sales);

    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();
    await _waitSnack(tester);

    // Order baru, pilih meja yang sudah terisi: ditolak dengan penjelasan.
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bill-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Meja 1 sudah punya bill'), findsOneWidget);
    await _waitSnack(tester);

    // Bill dengan nama pelanggan.
    await tester.tap(find.byKey(const Key('named-bill-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('named-bill-field')), 'Pak Budi');
    await tester.tap(find.byKey(const Key('named-bill-ok')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'bill-target-label'), 'Pak Budi · belum disimpan');
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();

    final bills = await sales.watchOpenBills().first;
    expect([for (final b in bills) b.label], ['Meja 1', 'Pak Budi']);
    expect(bills.last.diningTableId, isNull);
  });

  testWidgets('HP: memilih meja belum menyimpan bill; Simpan bill mengisi angka Meja', (tester) async {
    final sales = _salesWithTables();
    await _pump(tester, sales, size: const Size(360, 780));
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cart-bar')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('bill-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();
    expect(_label(tester, 'bill-target-label'), 'Meja 1 · belum disimpan');
    expect(await sales.watchOpenBills().first, isEmpty);

    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-bill')), findsNothing, reason: 'panel keranjang tertutup');
    expect(find.text('Bill Meja 1 disimpan.'), findsOneWidget);
    expect(find.text('Keranjang kosong'), findsOneWidget);
    expect(_label(tester, 'tables-button-label'), 'Meja (1)');
  });

  testWidgets('HP: gagal menyimpan bill tampil di atas panel keranjang dan isi keranjang tetap', (tester) async {
    final sales = _salesWithTables()..failSaves = true;
    await _pump(tester, sales, size: const Size(360, 780));
    await tester.tap(find.byKey(const Key('menu-mie-ayam')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cart-bar')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('table-t-1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bill-error')), findsOneWidget);
    expect(find.text('Bill BELUM tersimpan. Coba lagi.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('bill-error-ok')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cart-qty-mie-ayam')), findsOneWidget);

    // Setelah penyimpanan pulih, tombol yang sama berhasil.
    sales.failSaves = false;
    await tester.tap(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    expect((await sales.watchOpenBills().first).single.label, 'Meja 1');
  });

  testWidgets('HP dimiringkan: Simpan bill dan Bayar bisa dicapai dengan menggeser', (tester) async {
    final sales = _salesWithTables();
    // Overflow otomatis menggagalkan tes ini.
    await _pump(tester, sales, size: const Size(812, 360));
    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cart-bar')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('pay-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-button')).hitTestable(), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('save-bill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-bill')).hitTestable(), findsOneWidget);
  });

  testWidgets('tutup shift ditolak selama masih ada bill terbuka', (tester) async {
    final sales = _salesWithTables();
    await sales.saveOpenBill(const OpenBillDraft(
      label: 'Meja 2',
      diningTableId: 't-2',
      orderType: OrderType.dineIn,
      lines: [],
      grandTotal: 0,
    ));
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: CloseShiftPage(sales: sales, onClosed: () {})));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('close-shift-open-bills')), findsOneWidget);
    expect(find.textContaining('Meja 2'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('counted-cash')), '0');
    await tester.pump();
    final next = tester.widget<FilledButton>(find.byKey(const Key('review-shift')));
    expect(next.onPressed, isNull);
    await expectLater(sales.closeShift(countedCash: 0), throwsA(isA<ShiftHasOpenBillsException>()));
  });
}
