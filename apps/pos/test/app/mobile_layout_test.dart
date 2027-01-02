// Alur kasir di layar HP (360 × 780 dp, ukuran Android paling umum).
// Overflow ("RenderFlex overflowed") otomatis menggagalkan tes, jadi tes ini
// sekaligus menjaga agar tidak ada lagi tampilan yang terpotong di HP.
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:material_ui/material_ui.dart';

const phone = Size(360, 780);

void usePhone(WidgetTester tester, [Size size = phone]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> pumpDemoApp(WidgetTester tester) async {
  await tester.pumpWidget(const PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: InMemoryMenuRepository(sampleMenu),
    cashierDirectory: InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: InMemoryPinVerifier(samplePins),
  ));
  await tester.pumpAndSettle();
}

Future<void> loginRina(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('cashier-demo-rina')));
  await tester.pumpAndSettle();
  for (final d in '1234'.split('')) {
    await tester.ensureVisible(find.byKey(Key('pin-key-$d')));
    await tester.tap(find.byKey(Key('pin-key-$d')));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('HP: login PIN tampil utuh dan bisa dipakai', (tester) async {
    usePhone(tester);
    await pumpDemoApp(tester);
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
    expect(find.text('PIN Rina'), findsNothing);

    await tester.tap(find.byKey(const Key('cashier-demo-rina')));
    await tester.pumpAndSettle();
    expect(find.text('PIN Rina'), findsOneWidget);

    // Semua tombol PIN berada di dalam lebar layar (tidak terpotong ke kanan).
    for (final k in ['1', '3', '9', 'hapus', '0']) {
      final rect = tester.getRect(find.byKey(Key('pin-key-$k')));
      expect(rect.right, lessThanOrEqualTo(phone.width), reason: 'tombol $k keluar layar');
    }

    await loginRina(tester);
    expect(find.byKey(const Key('cart-bar')), findsOneWidget);
  });

  testWidgets('HP: pesan menu → buka keranjang → bayar tunai → selesai', (tester) async {
    usePhone(tester);
    await pumpDemoApp(tester);
    await loginRina(tester);

    expect(find.text('Keranjang kosong'), findsOneWidget);
    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.tap(find.byKey(const Key('menu-nasi-goreng')));
    await tester.pumpAndSettle();
    expect(find.text('Keranjang (2 item)'), findsOneWidget);

    await tester.tap(find.byKey(const Key('cart-bar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pay-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('pay-button')));
    await tester.pumpAndSettle();
    expect(find.text('Bayar Tunai'), findsOneWidget);
    // Panel keranjang sudah ditutup sebelum pindah ke layar bayar.
    expect(find.byKey(const Key('pay-button')), findsNothing);

    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);

    await tester.tap(find.byKey(const Key('done-button')));
    await tester.pumpAndSettle();
    expect(find.text('Keranjang kosong'), findsOneWidget);
  });

  testWidgets('HP dimiringkan: login PIN → pesan → bayar tunai → selesai', (tester) async {
    usePhone(tester, const Size(812, 360));
    await pumpDemoApp(tester);
    await loginRina(tester);

    Future<void> tapKey(String key) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tapKey('menu-nasi-goreng');
    await tapKey('cart-bar');
    await tapKey('pay-button');
    await tapKey('confirm-payment-button');
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    await tapKey('done-button');
    expect(find.text('Keranjang kosong'), findsOneWidget);
  });

  testWidgets('HP: pilih kategori lewat chip', (tester) async {
    usePhone(tester);
    await pumpDemoApp(tester);
    await loginRina(tester);
    await tester.tap(find.byKey(const Key('category-non-kopi')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('menu-es-teh')), findsOneWidget);
  });

  testWidgets('HP: login owner dan daftar Cabang tampil utuh', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      menuRepository: const InMemoryMenuRepository(sampleMenu),
      cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: const InMemoryPinVerifier(samplePins),
      server: ServerServices(
        ownerAuth: InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'}),
        outlets: InMemoryOutletRepository([
          Outlet(id: 'o-1', tenantId: 't-a', name: 'Warung A - Pusat', pricing: sampleOutletPricing),
        ]),
        devices: InMemoryDeviceRegistry(),
        deviceStore: InMemoryDeviceRegistrationStore(),
        deviceAuth: InMemoryDeviceAuth(),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
    await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
    await tester.tap(find.byKey(const Key('owner-login-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Warung A - Pusat'), findsOneWidget);

    // Layar daftar perangkat juga harus utuh di HP.
    await tester.tap(find.text('Warung A - Pusat'));
    await tester.pumpAndSettle();
    expect(find.text('Daftarkan Perangkat'), findsOneWidget);
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('tablet landscape tetap memakai tata letak berdampingan', (tester) async {
    usePhone(tester, const Size(1280, 800));
    await pumpDemoApp(tester);
    await loginRina(tester);
    expect(find.byKey(const Key('cart-bar')), findsNothing);
    expect(find.byKey(const Key('pay-button')), findsOneWidget);
  });
}
