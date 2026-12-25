import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/discount_page.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/order/order_page.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:fnb_pos/features/receipt/receipt.dart';
import 'package:fnb_pos/features/receipt/receipt_layout.dart';
import 'package:fnb_pos/features/sales/order_rows.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:material_ui/material_ui.dart';

const steak = MenuItem(id: 'steak', categoryId: 'm', name: 'Steak Sirloin', price: 80000);

// Sama dengan test vector "pembulatan Rp100 turun setelah diskon order 15% dan service".
const pricing = OutletPricing(taxBps: 1000, serviceChargeBps: 500, taxOnService: true, roundingUnit: 100);

ApprovedDiscount approved(Discount d) =>
    ApprovedDiscount(discount: d, reason: 'Promo member', approvedBy: 'demo-sari', approverName: 'Sari');

void main() {
  group('keranjang', () {
    late CartCubit cart;
    setUp(() => cart = CartCubit(pricing: pricing));
    tearDown(() => cart.close());

    test('diskon 15% mengikuti test vector: total Rp78.500', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const PercentDiscount(1500)));
      final t = cart.state.totals;
      expect(t.orderDiscount, 12000);
      expect(t.discountedSubtotal, 68000);
      expect(t.serviceCharge, 3400);
      expect(t.tax, 7140);
      expect(t.rounding, -40);
      expect(t.grandTotal, 78500);
      expect(t.lines.single.orderDiscountShare, 12000);
      expect(cart.state.discount?.label, 'Diskon 15%');
    });

    test('diskon persen ikut menyesuaikan saat jumlah berubah', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const PercentDiscount(1000)))
        ..increment('steak');
      expect(cart.state.totals.orderDiscount, 16000);
    });

    test('diskon nominal tidak pernah melebihi subtotal', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const AmountDiscount(100000)));
      expect(cart.state.totals.orderDiscount, 80000);
      expect(cart.state.totals.grandTotal, 0);
    });

    test('hapus diskon mengembalikan total normal', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const AmountDiscount(5000)))
        ..removeDiscount();
      expect(cart.state.discount, isNull);
      expect(cart.state.totals.orderDiscount, 0);
    });

    test('keranjang kosong tidak bisa diberi diskon', () {
      cart.applyDiscount(approved(const AmountDiscount(5000)));
      expect(cart.state.discount, isNull);
    });

    test('order berikutnya tidak mewarisi diskon (kosongkan atau baris habis)', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const AmountDiscount(5000)))
        ..clear()
        ..add(steak);
      expect(cart.state.discount, isNull);
      expect(cart.state.totals.orderDiscount, 0);

      cart
        ..applyDiscount(approved(const AmountDiscount(5000)))
        ..decrement('steak')
        ..add(steak);
      expect(cart.state.discount, isNull);
    });

    test('ganti tipe order tidak menghapus diskon', () {
      cart
        ..add(steak)
        ..applyDiscount(approved(const AmountDiscount(5000)))
        ..setOrderType(OrderType.takeaway);
      expect(cart.state.discount, isNotNull);
    });
  });

  test('isian diskon: persen 1-100, nominal minimal Rp1', () {
    expect(parseDiscountInput(DiscountKind.percent, '10'), isA<PercentDiscount>().having((d) => d.bps, 'bps', 1000));
    expect(parseDiscountInput(DiscountKind.percent, '100'), isA<PercentDiscount>().having((d) => d.bps, 'bps', 10000));
    expect(parseDiscountInput(DiscountKind.percent, '101'), isNull);
    expect(parseDiscountInput(DiscountKind.percent, '0'), isNull);
    expect(parseDiscountInput(DiscountKind.percent, ''), isNull);
    expect(parseDiscountInput(DiscountKind.amount, '5000'), isA<AmountDiscount>().having((d) => d.amount, 'amount', 5000));
    expect(parseDiscountInput(DiscountKind.amount, '0'), isNull);
  });

  test('baris order menyimpan jenis, nilai, alasan, dan penyetuju diskon', () {
    final cart = CartCubit(pricing: pricing)
      ..add(steak)
      ..applyDiscount(approved(const PercentDiscount(1500)));
    addTearDown(cart.close);
    var n = 0;
    rows(ApprovedDiscount? discount) => rowsForPaidOrder(
          order: PaidOrder(
            lines: cart.state.lines,
            orderType: OrderType.dineIn,
            pricing: pricing,
            totals: cart.state.totals,
            tendered: 100000,
            discount: discount,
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

    final r = rows(cart.state.discount);
    final order = r.first.values;
    expect(order['order_discount_type'], 'percent');
    expect(order['order_discount_value'], 1500);
    expect(order['discount_reason'], 'Promo member');
    expect(order['discount_approved_by'], 'demo-sari');
    expect(order['order_discount'], 12000);
    expect(order['grand_total'], 78500);
    expect(r[1].values['order_discount_share'], 12000);
    expect(r.last.values['amount'], 78500);

    final plain = CartCubit(pricing: pricing)..add(steak);
    addTearDown(plain.close);
    final noDiscount = rowsForPaidOrder(
      order: PaidOrder(
        lines: plain.state.lines,
        orderType: OrderType.dineIn,
        pricing: pricing,
        totals: plain.state.totals,
        tendered: 100000,
      ),
      orderId: 'o2',
      receiptNo: 'R2',
      tenantId: 't',
      outletId: 'cab',
      deviceId: 'd',
      shiftId: 's',
      now: DateTime.utc(2026, 12, 25, 3),
      newId: () => 'x${++n}',
    ).first.values;
    expect(noDiscount.containsKey('discount_approved_by'), isFalse,
        reason: 'order tanpa diskon tidak mengirim kolom baru');
  });

  test('struk mencetak label diskon dan tetap terbaca setelah disimpan', () {
    final cart = CartCubit(pricing: pricing)
      ..add(steak)
      ..applyDiscount(approved(const PercentDiscount(1500)));
    addTearDown(cart.close);
    final receipt = ReceiptData.fromOrder(
      PaidOrder(
        lines: cart.state.lines,
        orderType: OrderType.dineIn,
        pricing: pricing,
        totals: cart.state.totals,
        tendered: 100000,
        discount: cart.state.discount,
      ),
      outletName: 'Kopi Senja',
      receiptNo: 'R1',
      at: DateTime(2026, 12, 25, 9),
    );
    final restored = ReceiptData.fromJson(jsonDecode(jsonEncode(receipt.toJson())) as Map<String, dynamic>);
    final text = layoutReceipt(restored).map((l) => l.text).join('\n');
    expect(text, contains('Diskon 15%'));
    expect(text, contains('-12.000'));
  });

  group('layar diskon', () {
    Future<ApprovedDiscount?> openDiscount(WidgetTester tester) async {
      ApprovedDiscount? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<ApprovedDiscount>(MaterialPageRoute(
                builder: (_) => const DiscountPage(
                  subtotal: 58000,
                  staff: InMemoryCashierDirectory(sampleCashiers),
                  pins: InMemoryPinVerifier(samplePins),
                ),
              ));
            },
            child: const Text('buka'),
          ),
        ),
      ));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('PIN salah ditolak; PIN manager benar memasang diskon', (tester) async {
      ApprovedDiscount? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<ApprovedDiscount>(MaterialPageRoute(
                builder: (_) => const DiscountPage(
                  subtotal: 58000,
                  staff: InMemoryCashierDirectory(sampleCashiers),
                  pins: InMemoryPinVerifier(samplePins),
                ),
              ));
            },
            child: const Text('buka'),
          ),
        ),
      ));
      await tester.tap(find.text('buka'));
      await tester.pumpAndSettle();

      final confirm = find.byKey(const Key('confirm-discount'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

      await tester.enterText(find.byKey(const Key('discount-value')), '10');
      await tester.enterText(find.byKey(const Key('discount-reason')), 'Promo member');
      await tester.pump();
      expect(find.text('Potongan Rp5.800'), findsOneWidget);
      // Hanya Sari yang manager, jadi langsung terpilih.
      expect(tester.widget<ChoiceChip>(find.byKey(const Key('discount-approver-demo-sari'))).selected, isTrue);

      await tester.enterText(find.byKey(const Key('discount-pin')), '1234');
      await tester.pump();
      // Layar uji 800×600: tombol ada di bawah, perlu digulir dulu.
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.text('PIN manager salah.'), findsOneWidget);
      expect(result, isNull);

      await tester.enterText(find.byKey(const Key('discount-pin')), '0000');
      await tester.pump();
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result, isNotNull);
      expect(result!.approvedBy, 'demo-sari');
      expect(result!.reason, 'Promo member');
      expect(result!.discount, isA<PercentDiscount>().having((d) => d.bps, 'bps', 1000));
    });

    testWidgets('nominal melebihi subtotal diberi keterangan dibatasi', (tester) async {
      await openDiscount(tester);
      await tester.tap(find.text('Nominal'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('discount-value')), '70000');
      await tester.pump();
      expect(find.text('Potongan Rp58.000 (dibatasi sebesar subtotal)'), findsOneWidget);
    });

    testWidgets('persen di atas 100 ditolak', (tester) async {
      await openDiscount(tester);
      await tester.enterText(find.byKey(const Key('discount-value')), '150');
      await tester.pump();
      expect(find.text('Isi 1 sampai 100.'), findsOneWidget);
    });
  });

  testWidgets('kasir memasang dan menghapus diskon dari keranjang', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cart = CartCubit(pricing: sampleOutletPricing);
    addTearDown(cart.close);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider.value(
        value: cart,
        child: const OrderPage(
          outletName: sampleOutletName,
          cashierName: 'Rina',
          menuRepository: InMemoryMenuRepository(sampleMenu),
          staff: InMemoryCashierDirectory(sampleCashiers),
          pins: InMemoryPinVerifier(samplePins),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final button = find.byKey(const Key('discount-button'));
    expect(tester.widget<TextButton>(button).onPressed, isNull, reason: 'keranjang kosong');

    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('discount-value')), '10');
    await tester.enterText(find.byKey(const Key('discount-reason')), 'Promo');
    await tester.enterText(find.byKey(const Key('discount-pin')), '0000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-discount')));
    await tester.pumpAndSettle();

    expect(find.text('Diskon 10%'), findsOneWidget);
    expect(find.text('Disetujui Sari'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('total-diskon'))).data, '-5.000');
    expect(find.text(formatRupiah(cart.state.totals.grandTotal, symbol: true)), findsOneWidget);
    expect(find.text('Ubah diskon'), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove-discount')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('total-diskon')), findsNothing);
    expect(cart.state.totals.orderDiscount, 0);
  });

  testWidgets('tanpa daftar manager tombol Diskon tidak tampil', (tester) async {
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
    expect(find.byKey(const Key('discount-button')), findsNothing);
  });

  test('peran Manager yang boleh menyetujui', () {
    expect(sampleCashiers.where((c) => c.canApprove).map((c) => c.name), ['Sari']);
  });
}
