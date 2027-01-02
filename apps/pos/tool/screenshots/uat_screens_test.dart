// Merender layar kasir dengan data contoh menjadi PNG untuk UAT visual.
// Jalankan: flutter test tool/screenshots/uat_screens_test.dart --update-goldens
// Hasil: tool/screenshots/out/*.png (tidak di-commit).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/app/theme.dart';
import 'package:fnb_pos/features/daily_sales/daily_sales_page.dart';
import 'package:fnb_pos/features/daily_sales/daily_sales_repository.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/features/shift_monitor/shift_monitor_repository.dart';
import 'package:fnb_pos/features/staff_pin/staff_repository.dart';
import 'package:fnb_pos/sync/sync_session.dart';
import 'package:fnb_pos/sync/sync_state.dart';
import 'package:material_ui/material_ui.dart';

/// Tanpa ini teks tes tampil sebagai kotak.
Future<void> _loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
  final dir = Directory('${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
  final roboto = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('${dir.path}/Roboto-$weight.ttf').readAsBytesSync();
    roboto.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await roboto.load();
}

void main() {
  setUpAll(_loadFonts);

  for (final (name, size) in [
    ('hp', const Size(360, 780)),
    ('hp-miring', const Size(812, 360)),
    ('tablet', const Size(1280, 800)),
  ]) {
    testWidgets('layar kasir $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var step = 0;
      Future<void> shot(String label) => expectLater(
            find.byType(PosApp),
            matchesGoldenFile('out/$name-${(++step).toString().padLeft(2, '0')}-$label.png'),
          );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> tapKey(String key) => tap(find.byKey(Key(key)));

      const outlet = Outlet(id: 'o', tenantId: 't', name: sampleOutletName, pricing: sampleOutletPricing);
      await tester.pumpWidget(PosApp(
        outletName: sampleOutletName,
        outletPricing: sampleOutletPricing,
        menuRepository: const InMemoryMenuRepository(sampleMenu),
        cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
        pinVerifier: const InMemoryPinVerifier(samplePins),
        server: ServerServices(
          ownerAuth: InMemoryOwnerAuthRepository(const {}),
          outlets: InMemoryOutletRepository(const [outlet]),
          devices: InMemoryDeviceRegistry(),
          deviceStore: InMemoryDeviceRegistrationStore(),
          deviceAuth: InMemoryDeviceAuth(),
          openSync: (_) async => SyncSession(
            menu: const InMemoryMenuRepository(sampleMenu),
            cashiers: const InMemoryCashierDirectory(sampleCashiers),
            pins: const InMemoryPinVerifier(samplePins),
            sales: InMemorySalesRepository(),
            status: Stream.value(SyncSnapshot(connected: true, lastSyncedAt: DateTime.now())),
          ),
        ),
        registration: const DeviceRegistration(
          deviceId: 'd-1',
          deviceName: 'Kasir 1',
          mode: DeviceMode.pos,
          outlet: outlet,
          credentials: DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
        ),
      ));
      await tester.pumpAndSettle();
      await shot('pin');
      await tapKey('cashier-demo-rina');
      for (final d in samplePins['demo-rina']!.split('')) {
        await tapKey('pin-key-$d');
      }
      await tester.enterText(find.byKey(const Key('opening-cash')), '200000');
      await tester.pump();
      await shot('buka-shift');
      await tapKey('open-shift');

      Future<void> openPayment() async {
        if (name.startsWith('hp')) await tapKey('cart-bar');
        await tapKey('pay-button');
      }

      await tapKey('menu-nasi-goreng');
      await tapKey('menu-nasi-goreng');
      await tapKey('menu-mie-ayam');
      await shot('order');
      await openPayment();
      await tapKey('suggestion-100000');
      await shot('bayar');
      await tapKey('confirm-payment-button');
      await shot('berhasil');
      await tapKey('show-receipt');
      await shot('struk');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapKey('done-button');

      await tapKey('menu-mie-ayam');
      await openPayment();
      await tap(find.text('QRIS'));
      await tapKey('confirm-payment-button');
      await tapKey('done-button');
      await tapKey('shift-menu');
      await tap(find.text('Riwayat & void'));
      await tapKey('void-order-2');
      await tester.enterText(find.byKey(const Key('void-reason')), 'pelanggan batal');
      await tester.enterText(find.byKey(const Key('void-pin')), samplePins['demo-sari']!);
      await tester.pump();
      await tapKey('confirm-void');
      await tester.pumpAndSettle(const Duration(seconds: 5));
      await shot('riwayat');
      await tapKey('receipt-order-2');
      await shot('struk-salinan-void');
    });

    testWidgets('laporan harian $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildPosTheme(),
        home: DailySalesPage(
          outletId: 'o',
          outletName: sampleOutletName,
          clock: () => DateTime(2026, 12, 24, 20),
          repository: InMemoryDailySalesRepository({
            DateTime(2026, 12, 24): const DailySales(
              orderCount: 2,
              subtotal: 80000,
              serviceCharge: 4000,
              tax: 8400,
              rounding: 0,
              grandTotal: 92400,
              cash: 75100,
              qris: 17300,
              qrisPending: 17300,
              voidCount: 1,
              voidTotal: 17300,
              products: [
                (name: 'Nasi Goreng', qty: 2, amount: 50000),
                (name: 'Mie Ayam', qty: 2, amount: 30000),
              ],
            ),
          }),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name-09-laporan.png'));
    });

    testWidgets('lepas perangkat $name', (tester) async {
      tester.view.physicalSize = size * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      const outlet = Outlet(id: 'o', tenantId: 't', name: sampleOutletName, pricing: sampleOutletPricing);
      await tester.pumpWidget(PosApp(
        outletName: sampleOutletName,
        outletPricing: sampleOutletPricing,
        menuRepository: const InMemoryMenuRepository(sampleMenu),
        cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
        pinVerifier: const InMemoryPinVerifier(samplePins),
        server: ServerServices(
          ownerAuth: InMemoryOwnerAuthRepository(const {}),
          outlets: InMemoryOutletRepository(const [outlet]),
          devices: InMemoryDeviceRegistry(),
          deviceStore: InMemoryDeviceRegistrationStore(),
          deviceAuth: InMemoryDeviceAuth(),
          openSync: (_) async => SyncSession(
            menu: const InMemoryMenuRepository(sampleMenu),
            cashiers: const InMemoryCashierDirectory(sampleCashiers),
            pins: const InMemoryPinVerifier(samplePins),
            sales: InMemorySalesRepository(),
            status: const Stream.empty(),
            hasPendingUploads: () async => true,
          ),
          ownerArea: OwnerArea(
            auth: InMemoryOwnerAuthRepository(const {'owner@contoh.test': 'data-contoh'}),
            outlets: InMemoryOutletRepository(const [outlet]),
            staff: InMemoryStaffRepository(const []),
            shifts: InMemoryShiftMonitorRepository(),
            dailySales: InMemoryDailySalesRepository(),
            devices: InMemoryDeviceRevoker(),
          ),
        ),
        registration: const DeviceRegistration(
          deviceId: 'd-1',
          deviceName: 'Kasir 1',
          mode: DeviceMode.pos,
          outlet: outlet,
          credentials: DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
        ),
      ));
      await tester.pumpAndSettle();
      Future<void> tapKey(String key) async {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
      }

      await tapKey('owner-area');
      await tester.enterText(find.byKey(const Key('owner-email')), 'owner@contoh.test');
      await tester.enterText(find.byKey(const Key('owner-password')), 'data-contoh');
      await tapKey('owner-login-submit');
      await expectLater(find.byType(PosApp), matchesGoldenFile('out/$name-10-owner.png'));
      await tapKey('detach-device');
      await tapKey('confirm-detach');
      await expectLater(find.byType(PosApp), matchesGoldenFile('out/$name-11-lepas-ditolak.png'));
    });
  }
}
