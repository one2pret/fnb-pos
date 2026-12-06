import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_list_page.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:material_ui/material_ui.dart';

const _pusat = Outlet(
  id: 'o-1',
  tenantId: 't-a',
  name: 'Warung A - Pusat',
  pricing: OutletPricing(taxBps: 1000, serviceChargeBps: 500, roundingUnit: 100),
);
const _cabang2 = Outlet(id: 'o-2', tenantId: 't-a', name: 'Warung A - Dago', pricing: OutletPricing(taxBps: 1000));

Future<InMemoryOwnerAuthRepository> pumpOwnerApp(WidgetTester tester, OutletRepository outlets) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'});
  await tester.pumpWidget(PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: const InMemoryMenuRepository(sampleMenu),
    cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: const InMemoryPinVerifier(samplePins),
    server: ServerServices(
      ownerAuth: auth,
      outlets: outlets,
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
        deviceAuth: InMemoryDeviceAuth(),
    ),
  ));
  await tester.pumpAndSettle();
  return auth;
}

Future<void> login(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
  await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
}

void main() {
  test('Outlet.fromRow membaca kolom SQL tabel outlets', () {
    final o = Outlet.fromRow({
      'id': 'o-1',
      'tenant_id': 't-a',
      'name': 'Pusat',
      'tax_bps': 1000,
      'prices_include_tax': false,
      'service_charge_bps': 500,
      'tax_on_service': true,
      'rounding_unit': 100,
    });
    expect(o.pricing.taxBps, 1000);
    expect(o.pricing.serviceChargeBps, 500);
    expect(o.pricing.roundingUnit, 100);
  });

  test('ringkasan pengaturan hitung', () {
    expect(outletPricingSummary(_pusat.pricing), 'PB1 10% · Service 5% · Bulat Rp100');
    expect(outletPricingSummary(const OutletPricing(taxBps: 1250, pricesIncludeTax: true)),
        'PB1 12,5% (termasuk harga)');
  });

  testWidgets('mode demo (tanpa Supabase) langsung ke login PIN', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      menuRepository: InMemoryMenuRepository(sampleMenu),
      cashierDirectory: InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: InMemoryPinVerifier(samplePins),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('owner login lalu melihat Cabang miliknya, pilih Cabang → daftar perangkat', (tester) async {
    await pumpOwnerApp(tester, InMemoryOutletRepository([_pusat, _cabang2]));
    expect(find.text('Masuk sebagai Owner'), findsOneWidget);

    await login(tester);
    expect(find.text('Pilih Cabang'), findsOneWidget);
    expect(find.text('Warung A - Pusat'), findsOneWidget);
    expect(find.text('Warung A - Dago'), findsOneWidget);

    await tester.tap(find.text('Warung A - Dago'));
    await tester.pumpAndSettle();
    expect(find.text('Daftarkan Perangkat'), findsOneWidget);
  });

  testWidgets('tidak punya Cabang → pesan kosong', (tester) async {
    await pumpOwnerApp(tester, InMemoryOutletRepository([]));
    await login(tester);
    expect(find.text('Belum ada Cabang untuk akun ini.'), findsOneWidget);
  });

  testWidgets('gagal memuat → pesan + Coba lagi berhasil', (tester) async {
    final repo = InMemoryOutletRepository([_pusat], fail: true);
    await pumpOwnerApp(tester, repo);
    await login(tester);
    expect(find.text('Daftar Cabang gagal dimuat. Periksa koneksi internet.'), findsOneWidget);

    repo.fail = false;
    await tester.tap(find.byKey(const Key('outlet-retry')));
    await tester.pumpAndSettle();
    expect(find.text('Warung A - Pusat'), findsOneWidget);
  });

  testWidgets('Keluar kembali ke login owner', (tester) async {
    final auth = await pumpOwnerApp(tester, InMemoryOutletRepository([_pusat]));
    await login(tester);
    await tester.tap(find.byKey(const Key('owner-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Masuk sebagai Owner'), findsOneWidget);
    expect(auth.signedInEmail, isNull);
  });
}
