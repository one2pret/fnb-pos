// Temuan UAT 2 Jan 2027: memutar HP di layar PIN mengganti daftar kasir dengan
// "Bad state: Stream has already been listened to", dan PIN pad tidak muat saat HP dimiringkan.
// Overflow otomatis menggagalkan tes ini.
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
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
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/sync/sync_session.dart';
import 'package:fnb_pos/sync/sync_state.dart';
import 'package:material_ui/material_ui.dart';

const _outlet = Outlet(id: 'o-1', tenantId: 't-1', name: 'Warung A - Pusat', pricing: OutletPricing(taxBps: 1000));

const _upright = Size(393, 886);
const _tilted = Size(886, 393);

Future<void> _rotate(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  await tester.pumpAndSettle();
}

/// Perangkat terdaftar: daftar staf dan shift datang dari stream yang baru siap nanti, seperti di HP.
Future<void> _pumpRegistered(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final sales = InMemorySalesRepository(
    shift: OpenShift(id: 's-1', cashierId: 'u-bambang', openingCash: 200000, openedAt: DateTime(2027, 1, 2, 15, 37)),
  );
  await tester.pumpWidget(PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: const InMemoryMenuRepository(sampleMenu),
    cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: const InMemoryPinVerifier(samplePins),
    server: ServerServices(
      ownerAuth: InMemoryOwnerAuthRepository(const {}),
      outlets: InMemoryOutletRepository(const [_outlet]),
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      openSync: (_) async => SyncSession(
        menu: const InMemoryMenuRepository(sampleMenu),
        cashiers: const InMemoryCashierDirectory([
          Cashier(userId: 'u-bambang', name: 'Bambang', roleLabel: 'Kasir'),
          Cashier(userId: 'u-sari', name: 'Sari', roleLabel: 'Manager'),
        ]),
        pins: const InMemoryPinVerifier({'u-bambang': '4821', 'u-sari': '9753'}),
        sales: sales,
        status: Stream.value(SyncSnapshot(connected: true, lastSyncedAt: DateTime.now())),
      ),
    ),
    registration: const DeviceRegistration(
      deviceId: 'd-1',
      deviceName: 'HP',
      mode: DeviceMode.pos,
      outlet: _outlet,
      credentials: DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
    ),
  ));
  await tester.pumpAndSettle();
}

void _expectUsable(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  expect(find.byType(ErrorWidget), findsNothing);
  expect(find.byKey(const Key('cashier-u-bambang')), findsOneWidget);
  expect(find.text('Shift terbuka: Bambang, sejak 15.37'), findsOneWidget);
}

void main() {
  testWidgets('HP diputar bolak-balik: daftar kasir dan shift tetap tampil, PIN tetap bisa dipakai', (tester) async {
    await _pumpRegistered(tester, _upright);
    _expectUsable(tester);

    await _rotate(tester, _tilted);
    _expectUsable(tester);

    // Kasir yang sudah dipilih dan angka yang sudah diketik tidak hilang saat HP diputar.
    await tester.tap(find.byKey(const Key('cashier-u-bambang')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pin-key-4')));
    await tester.pumpAndSettle();
    await _rotate(tester, _upright);
    _expectUsable(tester);
    expect(find.text('PIN Bambang'), findsOneWidget);
    expect(find.byKey(const Key('pin-dot-0-on')), findsOneWidget);

    for (final d in ['8', '2', '1']) {
      await tester.ensureVisible(find.byKey(Key('pin-key-$d')));
      await tester.tap(find.byKey(Key('pin-key-$d')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('cart-bar')), findsOneWidget);
  });

  for (final size in const [Size(812, 360), _tilted]) {
    testWidgets('HP dimiringkan ${size.width.toInt()}x${size.height.toInt()}: semua tombol PIN di dalam layar',
        (tester) async {
      await _pumpRegistered(tester, size);
      _expectUsable(tester);
      for (final k in ['1', '5', '9', 'hapus', '0']) {
        final rect = tester.getRect(find.byKey(Key('pin-key-$k')));
        expect(rect.bottom, lessThanOrEqualTo(size.height), reason: 'tombol $k keluar layar');
        expect(rect.right, lessThanOrEqualTo(size.width), reason: 'tombol $k keluar layar');
        expect(rect.height, greaterThanOrEqualTo(48), reason: 'tombol $k terlalu kecil untuk jari');
      }
    });
  }
}
