import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/app/uuid.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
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
  final deviceAuth = InMemoryDeviceAuth();

  ServerServices get server => ServerServices(
        ownerAuth: auth,
        outlets: InMemoryOutletRepository([_dago]),
        devices: registry,
        deviceStore: store,
        deviceAuth: deviceAuth,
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

const _creds = DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'pw-d-1');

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

  test('pendaftaran tersimpan dan terbaca kembali utuh, termasuk akun perangkat', () {
    const reg = DeviceRegistration(
        deviceId: 'd-1', deviceName: 'Kasir 1', mode: DeviceMode.kds, outlet: _dago, credentials: _creds);
    final back = DeviceRegistration.decode(reg.encode())!;
    expect(back.deviceId, 'd-1');
    expect(back.credentials?.email, 'device-d-1@devices.invalid');
    expect(back.credentials?.password, 'pw-d-1');
    expect(back.mode, DeviceMode.kds);
    expect(back.outlet.tenantId, 't-a');
    expect(back.outlet.pricing.serviceChargeBps, 500);
    expect(DeviceRegistration.decode('rusak'), isNull);
  });

  test('pendaftaran format lama (tanpa akun perangkat) terbaca tanpa kredensial', () {
    final old = '{"v":1,"device_id":"d-1","device_name":"Kasir 1","mode":"pos","outlet":${_jsonOutlet()}}';
    final back = DeviceRegistration.decode(old)!;
    expect(back.credentials, isNull);
  });

  test('respons register-device → kredensial; bentuk salah → null', () {
    final c = DeviceCredentials.fromResponse({'device_id': 'd-1', 'email': 'a@devices.invalid', 'password': 'x'});
    expect(c?.email, 'a@devices.invalid');
    expect(DeviceCredentials.fromResponse({'email': 'a@devices.invalid'}), isNull);
    expect(DeviceCredentials.fromResponse('teks'), isNull);
  });

  group('reasonForDeviceError (kode galat register-device → alasan)', () {
    test('kode dari Edge Function', () {
      expect(reasonForDeviceError(message: 'forbidden'), DeviceRegistrationFailureReason.forbidden);
      expect(reasonForDeviceError(message: 'unauthorized'), DeviceRegistrationFailureReason.sessionExpired);
      expect(reasonForDeviceError(message: 'device_revoked'), DeviceRegistrationFailureReason.deviceRevoked);
      expect(reasonForDeviceError(message: 'register_failed'), DeviceRegistrationFailureReason.unknown);
    });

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
    expect(h.deviceAuth.signedInEmail, startsWith('device-'), reason: 'tablet login sebagai akun perangkat');
    expect(h.store.saved?.credentials, isNotNull, reason: 'akun perangkat tersimpan untuk login ulang');
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('sinyal putus saat login perangkat → tetap masuk login PIN', (tester) async {
    useTablet(tester);
    final h = _Harness()..deviceAuth.offline = true;
    await tester.pumpWidget(h.app());
    await tester.pumpAndSettle();
    await loginAndPickOutlet(tester);
    await tester.enterText(find.byKey(const Key('device-name')), 'Kasir Depan');
    await tester.tap(find.byKey(const Key('register-device-submit')));
    await tester.pumpAndSettle();
    expect(h.store.saved?.credentials, isNotNull);
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
  });

  testWidgets('pendaftaran lama tanpa akun perangkat → diminta daftar ulang lewat login owner', (tester) async {
    useTablet(tester);
    final h = _Harness();
    const reg = DeviceRegistration(deviceId: 'd-1', deviceName: 'Kasir 1', mode: DeviceMode.pos, outlet: _dago);
    await tester.pumpWidget(h.app(registration: reg));
    await tester.pumpAndSettle();
    expect(find.text('Siapa yang bertugas?'), findsNothing);
    expect(find.byKey(const Key('owner-login-submit')), findsOneWidget);
  });

  testWidgets('buka ulang aplikasi → langsung login PIN Cabang terdaftar', (tester) async {
    useTablet(tester);
    final h = _Harness();
    const reg = DeviceRegistration(
        deviceId: 'd-1', deviceName: 'Kasir 1', mode: DeviceMode.pos, outlet: _dago, credentials: _creds);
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

String _jsonOutlet() => '{"id":"o-dago","tenant_id":"t-a","name":"Warung A - Dago","tax_bps":1000,'
    '"prices_include_tax":false,"service_charge_bps":500,"tax_on_service":true,"rounding_unit":100}';
