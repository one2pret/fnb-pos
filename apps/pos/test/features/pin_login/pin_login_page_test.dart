import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';

Future<void> pumpApp(WidgetTester tester) async {
  // Ukuran tablet landscape seperti di mockup.
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(const PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: InMemoryMenuRepository(sampleMenu),
    cashierDirectory: InMemoryCashierDirectory([
      Cashier(userId: 'u-rina', name: 'Rina', roleLabel: 'Kasir'),
      Cashier(userId: 'u-sari', name: 'Sari', roleLabel: 'Manager'),
    ]),
    pinVerifier: InMemoryPinVerifier({'u-rina': '1234', 'u-sari': '0000'}),
  ));
  await tester.pumpAndSettle();
}

Future<void> tapPin(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.byKey(Key('pin-key-$d')));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('kasir memilih nama, mengetik PIN benar, lalu masuk ke layar order', (tester) async {
    await pumpApp(tester);
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
    expect(find.text('Pilih kasir dulu'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cashier-u-rina')));
    await tester.pumpAndSettle();
    expect(find.text('PIN Rina'), findsOneWidget);

    await tapPin(tester, '1234');
    expect(find.text('Kasir: Rina'), findsOneWidget);
    expect(find.text('Kopi Senja · Dago'), findsOneWidget);
  });

  testWidgets('PIN salah menampilkan pesan dan sisa percobaan', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('cashier-u-rina')));
    await tester.pumpAndSettle();

    await tapPin(tester, '9999');
    expect(find.text('PIN salah. Sisa percobaan: 4'), findsOneWidget);
    expect(find.text('Kasir: Rina'), findsNothing);
  });

  testWidgets('tombol hapus mengurangi titik PIN yang terisi', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('cashier-u-sari')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('pin-key-1')));
    await tester.tap(find.byKey(const Key('pin-key-2')));
    await tester.pump();
    expect(find.byKey(const Key('pin-dot-1-on')), findsOneWidget);
    expect(find.byKey(const Key('pin-dot-2-off')), findsOneWidget);

    await tester.tap(find.byKey(const Key('pin-key-hapus')));
    await tester.pump();
    expect(find.byKey(const Key('pin-dot-0-on')), findsOneWidget);
    expect(find.byKey(const Key('pin-dot-1-off')), findsOneWidget);
  });
}
