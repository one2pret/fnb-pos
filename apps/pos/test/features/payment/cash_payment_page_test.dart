import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/payment/cash_payment_page.dart';
import 'package:material_ui/material_ui.dart';

Future<void> pumpPage(WidgetTester tester, {required int amountDue, required VoidCallback onSelesai}) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: CashPaymentPage(amountDue: amountDue, onSelesai: onSelesai),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('terbuka dengan uang pas; tombol konfirmasi langsung aktif', (tester) async {
    await pumpPage(tester, amountDue: 27700, onSelesai: () {});
    expect(find.text('Rp27.700'), findsWidgets);
    expect(find.text('Rp0'), findsOneWidget); // kembalian
    expect(tester.widget<FilledButton>(find.byKey(const Key('confirm-payment-button'))).onPressed, isNotNull);
  });

  testWidgets('mengetik uang kurang menonaktifkan tombol dan menampilkan "Kurang"', (tester) async {
    await pumpPage(tester, amountDue: 27700, onSelesai: () {});
    await tester.enterText(find.byKey(const Key('amount-received-field')), '20000');
    await tester.pumpAndSettle();
    expect(find.text('Kurang'), findsOneWidget);
    expect(find.text('Rp7.700'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('confirm-payment-button'))).onPressed, isNull);
  });

  testWidgets('tombol saran mengisi uang diterima dan menghitung kembalian', (tester) async {
    await pumpPage(tester, amountDue: 27700, onSelesai: () {});
    await tester.tap(find.byKey(const Key('suggestion-50000')));
    await tester.pumpAndSettle();
    expect(find.text('Rp22.300'), findsOneWidget);
  });

  testWidgets('konfirmasi bayar menampilkan struk, Selesai memanggil callback', (tester) async {
    var selesaiDipanggil = false;
    await pumpPage(tester, amountDue: 27700, onSelesai: () => selesaiDipanggil = true);
    await tester.tap(find.byKey(const Key('suggestion-30000')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();

    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('receipt-Kembalian'))).data, 'Rp2.300');
    expect(find.byKey(const Key('amount-received-field')), findsNothing);

    await tester.tap(find.byKey(const Key('done-button')));
    expect(selesaiDipanggil, isTrue);
  });
}
