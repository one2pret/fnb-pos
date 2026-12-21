import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:fnb_pos/sync/sync_session.dart';
import 'package:fnb_pos/sync/sync_state.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

/// Pengganti database lokal: menu dan status bisa diubah dari tes seperti data yang baru tersinkron.
class _FakeSyncedMenu implements MenuRepository {
  final _menu = StreamController<Menu>.broadcast();
  Menu current;
  _FakeSyncedMenu(this.current);

  void push(Menu m) {
    current = m;
    _menu.add(m);
  }

  @override
  Future<Menu> menuForThisOutlet() async => current;

  @override
  Stream<Menu> watchMenu() async* {
    yield current;
    yield* _menu.stream;
  }
}

Menu _menuWithPrice(int price) => Menu(
      categories: const [MenuCategory(id: 'c-makan', name: 'Makanan')],
      items: [MenuItem(id: 'p-nasgor', categoryId: 'c-makan', name: 'Nasi Goreng Server', price: price)],
    );

const _dago = Outlet(id: 'o-dago', tenantId: 't-a', name: 'Warung A - Dago', pricing: OutletPricing(taxBps: 1000));

void main() {
  testWidgets('perangkat terdaftar: menu dari sinkron, harga baru tampil tanpa restart, ada penanda sinkron',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final synced = _FakeSyncedMenu(_menuWithPrice(25000));
    final status = StreamController<SyncSnapshot>.broadcast();
    var opened = 0;
    final server = ServerServices(
      ownerAuth: InMemoryOwnerAuthRepository(const {}),
      outlets: InMemoryOutletRepository(const [_dago]),
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      openSync: () async {
        opened++;
        return SyncSession(
          menu: synced,
          cashiers: const InMemoryCashierDirectory([
            Cashier(userId: 'u-asli', name: 'Budi Asli', roleLabel: 'Kasir'),
          ]),
          pins: const InMemoryPinVerifier({'u-asli': '4821'}),
          status: (() async* {
            yield SyncSnapshot(connected: true, lastSyncedAt: DateTime.now());
            yield* status.stream;
          })(),
        );
      },
    );

    await tester.pumpWidget(PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      menuRepository: const InMemoryMenuRepository(sampleMenu),
      cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: const InMemoryPinVerifier(samplePins),
      server: server,
      registration: const DeviceRegistration(
        deviceId: 'd-1',
        deviceName: 'Kasir 1',
        mode: DeviceMode.pos,
        outlet: _dago,
        credentials: DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
      ),
    ));
    await tester.pumpAndSettle();

    // Staf dari data tersinkron, bukan data contoh.
    expect(find.text('Rina'), findsNothing);
    await tester.tap(find.byKey(const Key('cashier-u-asli')));
    await tester.pumpAndSettle();
    for (final d in '4821'.split('')) {
      await tester.tap(find.byKey(Key('pin-key-$d')));
      await tester.pumpAndSettle();
    }

    expect(opened, 1);
    expect(find.text('Nasi Goreng Server'), findsOneWidget, reason: 'menu dari database tersinkron, bukan contoh');
    expect(find.text('Nasi Goreng'), findsNothing);
    expect(find.text(formatRupiah(25000)), findsOneWidget);
    expect(find.text('Tersinkron baru saja'), findsOneWidget);

    // Owner mengubah harga di server → data tersinkron → layar ikut berubah tanpa restart.
    synced.push(_menuWithPrice(27000));
    await tester.pumpAndSettle();
    expect(find.text(formatRupiah(27000)), findsOneWidget);
    expect(find.text(formatRupiah(25000)), findsNothing);

    // Sinyal putus: penanda berubah, menu tetap ada.
    status.add(SyncSnapshot(connected: false, lastSyncedAt: DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(find.text('Nasi Goreng Server'), findsOneWidget);
  });

  testWidgets('mode demo (tanpa server) tidak menampilkan penanda sinkron', (tester) async {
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
    await tester.tap(find.byKey(const Key('cashier-demo-rina')));
    await tester.pumpAndSettle();
    for (final d in '1234'.split('')) {
      await tester.tap(find.byKey(Key('pin-key-$d')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('sync-indicator')), findsNothing);
  });
}
