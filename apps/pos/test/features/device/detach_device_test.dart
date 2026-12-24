import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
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
import 'package:material_ui/material_ui.dart';

const _outlet = Outlet(id: 'o-1', tenantId: 't-1', name: 'Dago', pricing: OutletPricing(taxBps: 1000));
const _menu = InMemoryMenuRepository(Menu(categories: [], items: []));

DeviceRegistration _registration(DeviceMode mode) => DeviceRegistration(
      deviceId: 'd-1',
      deviceName: 'Kasir 1',
      mode: mode,
      outlet: _outlet,
      credentials: const DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
    );

class _Harness {
  _Harness({DeviceMode mode = DeviceMode.pos}) : registration = _registration(mode) {
    store = InMemoryDeviceRegistrationStore(registration);
    deviceAuth.signedInEmail = registration.credentials!.email;
  }

  final DeviceRegistration registration;
  late final InMemoryDeviceRegistrationStore store;
  final deviceAuth = InMemoryDeviceAuth();
  final revoker = InMemoryDeviceRevoker();
  final ownerAuth = InMemoryOwnerAuthRepository({'owner@contoh.test': 'data-contoh'});
  final sales = InMemorySalesRepository();
  bool pending = false;
  int wiped = 0;

  Widget app() => PosApp(
        outletName: 'x',
        outletPricing: _outlet.pricing,
        menuRepository: _menu,
        cashierDirectory: const InMemoryCashierDirectory([]),
        pinVerifier: const InMemoryPinVerifier({}),
        server: ServerServices(
          ownerAuth: InMemoryOwnerAuthRepository(const {}),
          outlets: InMemoryOutletRepository(const [_outlet]),
          devices: InMemoryDeviceRegistry(),
          deviceStore: store,
          deviceAuth: deviceAuth,
          openSync: (_) async => SyncSession(
            menu: _menu,
            cashiers: const InMemoryCashierDirectory([]),
            pins: const InMemoryPinVerifier({}),
            sales: sales,
            status: const Stream.empty(),
            hasPendingUploads: () async => pending,
            wipe: () async => wiped++,
          ),
          ownerArea: OwnerArea(
            auth: ownerAuth,
            outlets: InMemoryOutletRepository(const [_outlet]),
            staff: InMemoryStaffRepository(const []),
            shifts: InMemoryShiftMonitorRepository(),
            dailySales: InMemoryDailySalesRepository(),
            devices: revoker,
          ),
        ),
        registration: registration,
      );

  void expectUntouched() {
    expect(wiped, 0);
    expect(store.saved, isNotNull);
    expect(deviceAuth.signedInEmail, isNotNull);
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(Key(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

Future<void> _openDetach(WidgetTester tester, _Harness h) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(h.app());
  await tester.pumpAndSettle();
  await _tap(tester, 'owner-area');
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@contoh.test');
  await tester.enterText(find.byKey(const Key('owner-password')), 'data-contoh');
  await _tap(tester, 'owner-login-submit');
  await _tap(tester, 'detach-device');
}

void main() {
  testWidgets('ditolak selama shift terbuka, lalu selama ada transaksi belum terkirim, lalu berhasil', (tester) async {
    final h = _Harness();
    await h.sales.openShift(cashierId: 'u-1', openingCash: 0);
    h.pending = true;
    await _openDetach(tester, h);

    await _tap(tester, 'confirm-detach');
    expect(find.textContaining('Shift di perangkat ini masih terbuka'), findsOneWidget);
    h.expectUntouched();

    await h.sales.closeShift(countedCash: 0);
    await _tap(tester, 'confirm-detach');
    expect(find.textContaining('belum terkirim'), findsOneWidget);
    h.expectUntouched();
    expect(h.revoker.revoked, isEmpty);

    h.pending = false;
    await _tap(tester, 'confirm-detach');
    expect(h.revoker.revoked, ['d-1']);
    expect(h.wiped, 1);
    expect(h.store.saved, isNull);
    expect(h.deviceAuth.signedInEmail, isNull);
    expect(h.ownerAuth.signedInEmail, isNull);
    // Perangkat kembali seperti baru: login owner, tanpa jalan kembali ke kasir.
    expect(find.text('Masuk sebagai Owner'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('offline atau bukan owner: tidak ada data yang terhapus', (tester) async {
    final h = _Harness();
    await _openDetach(tester, h);
    h.revoker.failWith = DeviceRegistrationFailureReason.network;
    await _tap(tester, 'confirm-detach');
    expect(find.textContaining('Server tidak bisa dihubungi'), findsOneWidget);
    h.expectUntouched();
    h.revoker.failWith = DeviceRegistrationFailureReason.forbidden;
    await _tap(tester, 'confirm-detach');
    expect(find.textContaining('bukan owner atau manager'), findsOneWidget);
    h.expectUntouched();
  });

  testWidgets('perangkat yang salah didaftarkan sebagai Dapur juga bisa dilepas', (tester) async {
    final h = _Harness(mode: DeviceMode.kds);
    await _openDetach(tester, h);
    await _tap(tester, 'confirm-detach');
    expect(h.store.saved, isNull);
    expect(find.text('Masuk sebagai Owner'), findsOneWidget);
  });
}
