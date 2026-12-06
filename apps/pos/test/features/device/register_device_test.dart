import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/app/uuid.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/device/register_device_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:material_ui/material_ui.dart';

const _dago = Outlet(
  id: 'o-dago',
  tenantId: 't-a',
  name: 'Warung A - Dago',
  pricing: OutletPricing(taxBps: 1000, serviceChargeBps: 500, roundingUnit: 100),
);

class _Harness {
  final auth = InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'});
  final registry = InMemoryDeviceRegistry();
  final store = InMemoryDeviceRegistrationStore();

  ServerServices get server => ServerServices(
        ownerAuth: auth,
        outlets: InMemoryOutletRepository([_dago]),
        devices: registry,
        deviceStore: store,
      );

  Widget app({DeviceRegistration? registration}) => PosApp(
        outletName: sampleOutletName,
        outletPricing: sampleOutletPricing,
        menuRepository: const InMemoryMenuRepository(sampleMenu),
        cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
        pinVerifier: const InMemoryPinVerifier(samplePins),
        server: server,
        registration: registration,
      );
}

Future<void> loginAndPickOutlet(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
  await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Warung A - Dago'));
  await tester.pumpAndSettle();
}

void useTablet(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('UUID v4 dibuat di perangkat', () {
    final a = newUuidV4();
    expect(a, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(newUuidV4(), isNot(a));
  });

  test('pendaftaran tersimpan dan terbaca kembali utuh', () {
    const reg = DeviceRegistration(deviceId: 'd-1', deviceName: 'Kasir 1', mode: DeviceMode.kds, outlet: _dago);
    final back = DeviceRegistration.decode(reg.encode())!;
    expect(back.deviceId, 'd-1');
    expect(back.mode, DeviceMode.kds);
    expect(back.outlet.tenantId, 't-a');
    expect(back.outlet.pricing.serviceChargeBps, 500);
    expect(DeviceRegistration.decode('rusak'), isNull);
  });

  group('reasonForDeviceError (error database → alasan)', () {
    test('kuota & langganan dari trigger', () {
      expect(reasonForDeviceError(message: 'quota_exceeded:devices'),
          DeviceRegistrationFailureReason.quotaExceeded);
      expect(reasonForDeviceError(message: 'subscription_inactive:grace'),
          DeviceRegistrationFailureReason.subscriptionGrace);
      expect(reasonForDeviceError(message: 'subscription_inactive:suspended'),
          DeviceRegistrationFailureReason.subscriptionSuspended);
    });

    test('ditolak RLS', () {
      expect(
        reasonForDeviceError(code: '42501', message: 'new row violates row-level security policy for table "devices"'),
        DeviceRegistrationFailureReason.forbidden,
      );
    });
  });

  test('cubit: percobaan ulang memakai ID perangkat yang sama', () async {
    final registry = InMemoryDeviceRegistry(failWith: DeviceRegistrationFailureReason.network);
    var n = 0;
    final cubit = RegisterDeviceCubit(outlet: _dago, registry: registry, newId: () => 'id-${n++}');
    await cubit.submit('Kasir 1');
    expect(cubit.state.failure, DeviceRegistrationFailureReason.network);
    registry.failWith = null;
    await cubit.submit('Kasir 1');
    expect(cubit.state.status, RegisterDeviceStatus.success);
    expect(registry.devices.keys, ['id-0']);
  });

  testWidgets('daftar sebagai kasir → tercatat di Cabang terpilih, tersimpan, owner logout, masuk login PIN',
      (tester) async {
    useTablet(tester);
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await loginAndPickOutlet(tester);

    expect(find.byKey(const Key('register-outlet-name')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('device-name')), 'Kasir Depan');
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();

    final device = h.registry.devices.values.single;
    expect(device.outletId, 'o-dago');
    expect(device.name, 'Kasir Depan');
    expect(device.mode, DeviceMode.pos);
    expect(h.store.saved?.outlet.id, 'o-dago');
    expect(h.auth.signedInEmail, isNull, reason: 'sesi owner tidak boleh tertinggal di perangkat kasir');
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('buka ulang aplikasi → langsung login PIN Cabang terdaftar', (tester) async {
    useTablet(tester);
    final h = _Harness();
    const reg = DeviceRegistration(deviceId: 'd-1', deviceName: 'Kasir 1', mode: DeviceMode.pos, outlet: _dago);
    await tester.pumpWidget(h.app(registration: reg));
    await tester.pumpAndSettle();
    expect(find.text('Masuk sebagai Owner'), findsNothing);
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('mode Dapur (KDS) → layar dapur', (tester) async {
    useTablet(tester);
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await loginAndPickOutlet(tester);
    await tester.tap(find.text('Dapur (KDS)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();
    expect(h.registry.devices.values.single.mode, DeviceMode.kds);
    expect(find.text('Layar Dapur (KDS)'), findsOneWidget);
  });

  testWidgets('kuota penuh → pesan upgrade paket, tidak tersimpan', (tester) async {
    useTablet(tester);
    final h = _Harness()..registry.failWith = DeviceRegistrationFailureReason.quotaExceeded;
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await loginAndPickOutlet(tester);
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('Kuota perangkat di paket Anda sudah penuh. Upgrade paket untuk menambah perangkat.'),
      findsOneWidget,
    );
    expect(h.store.saved, isNull);
  });

  testWidgets('nama kosong ditolak', (tester) async {
    useTablet(tester);
    final h = _Harness();
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await loginAndPickOutlet(tester);
    await tester.enterText(find.byKey(const Key('device-name')), '  ');
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Nama perangkat wajib diisi.'), findsOneWidget);
    expect(h.registry.devices, isEmpty);
  });
}
