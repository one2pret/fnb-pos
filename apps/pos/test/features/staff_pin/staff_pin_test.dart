import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:fnb_pos/features/staff_pin/staff_repository.dart';
import 'package:material_ui/material_ui.dart';

const _pusat = Outlet(id: 'o-1', tenantId: 't-a', name: 'Warung A - Pusat', pricing: OutletPricing(taxBps: 1000));

const _rina = StaffMember(membershipId: 'm-rina', userId: 'u-rina', name: 'Rina', roleLabel: 'Kasir', hasPin: false);

Future<InMemoryStaffRepository> openStaffPins(WidgetTester tester, {StaffPinFailureReason? failWith}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final staff = InMemoryStaffRepository([_rina], failWith: failWith);
  await tester.pumpWidget(PosApp(
    outletName: sampleOutletName,
    outletPricing: sampleOutletPricing,
    menuRepository: const InMemoryMenuRepository(sampleMenu),
    cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
    pinVerifier: const InMemoryPinVerifier(samplePins),
    server: ServerServices(
      ownerAuth: InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'}),
      outlets: InMemoryOutletRepository(const [_pusat]),
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      staff: staff,
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
  await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('manage-pins-o-1')));
  await tester.pumpAndSettle();
  return staff;
}

Future<void> enterPins(WidgetTester tester, String pin, String confirm) async {
  await tester.tap(find.byKey(const Key('set-pin-m-rina')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('new-pin')), pin);
  await tester.enterText(find.byKey(const Key('confirm-pin')), confirm);
  await tester.tap(find.byKey(const Key('save-pin')));
  await tester.pumpAndSettle();
}

void main() {
  test('validasi PIN baru di perangkat', () {
    expect(validateNewPin('4821', '4821'), isNull);
    expect(validateNewPin('482', '482'), 'PIN harus 4 angka.');
    expect(validateNewPin('7777', '7777'), 'PIN tidak boleh 4 angka yang sama.');
    expect(validateNewPin('4821', '4822'), 'Konfirmasi PIN tidak sama.');
  });

  test('kode galat set-pin → alasan', () {
    expect(reasonForSetPinError('forbidden'), StaffPinFailureReason.forbidden);
    expect(reasonForSetPinError('weak_pin'), StaffPinFailureReason.weakPin);
    expect(reasonForSetPinError('unauthorized'), StaffPinFailureReason.sessionExpired);
    expect(reasonForSetPinError('apa'), StaffPinFailureReason.unknown);
  });

  testWidgets('owner mengatur PIN kasir dari daftar Cabang', (tester) async {
    final staff = await openStaffPins(tester);
    expect(find.text('Kasir · Belum ada PIN'), findsOneWidget);

    await enterPins(tester, '4821', '4821');

    expect(staff.pins['m-rina'], '4821');
    expect(find.text('PIN Rina tersimpan.'), findsOneWidget);
    expect(find.text('Kasir · PIN sudah diatur'), findsOneWidget);
    expect(find.text('Ganti PIN'), findsOneWidget);
  });

  testWidgets('konfirmasi beda → tidak dikirim ke server', (tester) async {
    final staff = await openStaffPins(tester);
    await enterPins(tester, '4821', '4812');
    expect(find.text('Konfirmasi PIN tidak sama.'), findsOneWidget);
    expect(staff.pins, isEmpty);
  });

  testWidgets('server menolak (bukan pengelola staf ini) → pesan jelas, dialog tetap terbuka', (tester) async {
    await openStaffPins(tester, failWith: StaffPinFailureReason.forbidden);
    await enterPins(tester, '4821', '4821');
    expect(find.byKey(const Key('pin-error')), findsOneWidget);
    expect(find.textContaining('tidak berhak'), findsOneWidget);
    expect(find.byKey(const Key('save-pin')), findsOneWidget);
  });
}
