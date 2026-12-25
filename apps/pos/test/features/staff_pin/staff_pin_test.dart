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

const _rina = StaffMember(membershipId: 'm-rina', userId: 'u-rina', name: 'Rina', role: StaffRole.cashier, hasPin: false);
const _sari =
    StaffMember(membershipId: 'm-sari', userId: 'u-sari', name: 'Sari', role: StaffRole.manager, hasPin: true);
const _tono = StaffMember(
    membershipId: 'm-tono', userId: 'u-tono', name: 'Tono', role: StaffRole.cashier, hasPin: true, isActive: false);

Future<InMemoryStaffRepository> openStaff(
  WidgetTester tester, {
  List<StaffMember> staff = const [_rina],
  StaffFailureReason? failWith,
  bool owner = true,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = InMemoryStaffRepository(staff, failWith: failWith, canAppointManagers: owner);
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
      staff: repo,
    ),
  ));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
  await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
  await tester.tap(find.byKey(const Key('owner-login-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Staf'));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> enterPins(WidgetTester tester, String pin, String confirm) async {
  await tester.tap(find.byKey(const Key('set-pin-m-rina')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('new-pin')), pin);
  await tester.enterText(find.byKey(const Key('confirm-pin')), confirm);
  await tester.tap(find.byKey(const Key('save-pin')));
  await tester.pumpAndSettle();
}

Future<void> fillNewStaff(WidgetTester tester, {required String name, String? role, String? pin}) async {
  await tester.tap(find.byKey(const Key('add-staff')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('staff-name')), name);
  if (role != null) {
    await tester.tap(find.descendant(of: find.byKey(const Key('staff-role')), matching: find.text(role)));
    await tester.pumpAndSettle();
  }
  if (pin != null) {
    await tester.enterText(find.byKey(const Key('new-pin')), pin);
    await tester.enterText(find.byKey(const Key('confirm-pin')), pin);
  }
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('save-staff')));
  await tester.pumpAndSettle();
}

void main() {
  test('validasi PIN baru di perangkat', () {
    expect(validateNewPin('4821', '4821'), isNull);
    expect(validateNewPin('482', '482'), 'PIN harus 4 angka.');
    expect(validateNewPin('7777', '7777'), 'PIN tidak boleh 4 angka yang sama.');
    expect(validateNewPin('4821', '4822'), 'Konfirmasi PIN tidak sama.');
  });

  test('validasi nama staf', () {
    expect(validateStaffName('  Rina  Wati '), isNull);
    expect(tidyStaffName('  Rina  Wati '), 'Rina Wati');
    expect(validateStaffName('   '), 'Nama wajib diisi.');
    expect(validateStaffName('a' * 61), 'Nama paling banyak 60 huruf.');
  });

  test('kode galat server → alasan', () {
    expect(reasonForStaffError('forbidden'), StaffFailureReason.forbidden);
    expect(reasonForStaffError('42501'), StaffFailureReason.forbidden);
    expect(reasonForStaffError('weak_pin'), StaffFailureReason.weakPin);
    expect(reasonForStaffError('invalid_name'), StaffFailureReason.invalidName);
    expect(reasonForStaffError('unauthorized'), StaffFailureReason.sessionExpired);
    expect(reasonForStaffError('quota_exceeded:users'), StaffFailureReason.quotaFull);
    expect(reasonForStaffError('subscription_inactive:suspended'), StaffFailureReason.subscriptionInactive);
    expect(reasonForStaffError('staff_has_open_shift'), StaffFailureReason.hasOpenShift);
    expect(reasonForStaffError('apa'), StaffFailureReason.unknown);
    expect(reasonForStaffError(null), StaffFailureReason.unknown);
  });

  test('urutan: aktif dulu, lalu nama', () {
    expect(sortStaff([_tono, _sari, _rina]).map((s) => s.name), ['Rina', 'Sari', 'Tono']);
  });

  group('PIN staf', () {
    testWidgets('owner mengatur PIN kasir dari daftar Cabang', (tester) async {
      final staff = await openStaff(tester);
      expect(find.text('Kasir · Belum ada PIN'), findsOneWidget);

      await enterPins(tester, '4821', '4821');

      expect(staff.pins['m-rina'], '4821');
      expect(find.text('PIN Rina tersimpan.'), findsOneWidget);
      expect(find.text('Kasir · PIN sudah diatur'), findsOneWidget);
      expect(find.text('Ganti PIN'), findsOneWidget);
    });

    testWidgets('konfirmasi beda → tidak dikirim ke server', (tester) async {
      final staff = await openStaff(tester);
      await enterPins(tester, '4821', '4812');
      expect(find.text('Konfirmasi PIN tidak sama.'), findsOneWidget);
      expect(staff.pins, isEmpty);
    });

    testWidgets('server menolak (bukan pengelola staf ini) → pesan jelas, dialog tetap terbuka', (tester) async {
      await openStaff(tester, failWith: StaffFailureReason.forbidden);
      await enterPins(tester, '4821', '4821');
      expect(find.byKey(const Key('pin-error')), findsOneWidget);
      expect(find.textContaining('tidak berhak'), findsOneWidget);
      expect(find.byKey(const Key('save-pin')), findsOneWidget);
    });
  });

  group('Tambah staf', () {
    testWidgets('owner menambah kasir beserta PIN → langsung bisa dipakai di tablet', (tester) async {
      final repo = await openStaff(tester);
      await fillNewStaff(tester, name: '  Dimas   Putra ', pin: '5832');
      await save(tester);

      final dimas = repo.staff.singleWhere((s) => s.name == 'Dimas Putra');
      expect(dimas.role, StaffRole.cashier);
      expect(dimas.isActive, isTrue);
      expect(repo.pins[dimas.membershipId], '5832');
      expect(find.text('Dimas Putra ditambahkan.'), findsOneWidget);
      expect(find.byKey(Key('staff-${dimas.membershipId}')), findsOneWidget);
      expect(find.text('Kasir · PIN sudah diatur'), findsOneWidget);
    });

    testWidgets('PIN boleh dikosongkan, peran dapur', (tester) async {
      final repo = await openStaff(tester);
      await fillNewStaff(tester, name: 'Udin', role: 'Dapur');
      await save(tester);

      final udin = repo.staff.singleWhere((s) => s.name == 'Udin');
      expect(udin.role, StaffRole.kitchen);
      expect(udin.hasPin, isFalse);
      expect(find.text('Dapur · Belum ada PIN'), findsOneWidget);
    });

    testWidgets('nama kosong atau PIN tidak cocok → tidak dikirim', (tester) async {
      final repo = await openStaff(tester);
      await fillNewStaff(tester, name: '   ');
      await save(tester);
      expect(find.text('Nama wajib diisi.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('staff-name')), 'Dimas');
      await tester.enterText(find.byKey(const Key('new-pin')), '5832');
      await tester.enterText(find.byKey(const Key('confirm-pin')), '5833');
      await save(tester);
      expect(find.text('Konfirmasi PIN tidak sama.'), findsOneWidget);
      expect(repo.created, 0);
    });

    testWidgets('kuota user penuh → pesan jelas, formulir tetap terbuka', (tester) async {
      final repo = await openStaff(tester, failWith: StaffFailureReason.quotaFull);
      await fillNewStaff(tester, name: 'Dimas');
      await save(tester);

      expect(find.byKey(const Key('staff-error')), findsOneWidget);
      expect(find.textContaining('Kuota user paket sudah penuh'), findsOneWidget);
      expect(find.byKey(const Key('save-staff')), findsOneWidget);
      expect(repo.created, 0);
    });

    testWidgets('jawaban server tidak sampai lalu Simpan lagi → staf tidak dobel', (tester) async {
      final repo = await openStaff(tester);
      repo.dropNextReply = true;
      await fillNewStaff(tester, name: 'Dimas');
      await save(tester);
      expect(find.textContaining('Tidak bisa terhubung'), findsOneWidget);

      await save(tester);

      expect(find.byKey(const Key('save-staff')), findsNothing);
      expect(repo.created, 1);
      expect(repo.staff.where((s) => s.name == 'Dimas'), hasLength(1));
    });

    testWidgets('manager Cabang tidak bisa mengangkat manager atau mengubah manager', (tester) async {
      await openStaff(tester, staff: const [_rina, _sari], owner: false);
      expect(find.byKey(const Key('edit-staff-m-sari')), findsNothing);
      expect(find.byKey(const Key('set-pin-m-sari')), findsNothing);
      expect(find.byKey(const Key('edit-staff-m-rina')), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-staff')));
      await tester.pumpAndSettle();
      final roles = find.byKey(const Key('staff-role'));
      expect(find.descendant(of: roles, matching: find.text('Kasir')), findsOneWidget);
      expect(find.descendant(of: roles, matching: find.text('Dapur')), findsOneWidget);
      expect(find.descendant(of: roles, matching: find.text('Manager')), findsNothing);
    });
  });

  group('Ubah dan nonaktifkan', () {
    testWidgets('owner mengganti nama dan mengangkat kasir jadi manager', (tester) async {
      final repo = await openStaff(tester);
      await tester.tap(find.byKey(const Key('edit-staff-m-rina')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('staff-name')), 'Rina Wati');
      await tester.tap(find.descendant(of: find.byKey(const Key('staff-role')), matching: find.text('Manager')));
      await tester.pumpAndSettle();
      await save(tester);

      final rina = repo.staff.single;
      expect(rina.name, 'Rina Wati');
      expect(rina.role, StaffRole.manager);
      expect(find.text('Perubahan Rina Wati tersimpan.'), findsOneWidget);
      expect(find.text('Manager · Belum ada PIN'), findsOneWidget);
    });

    testWidgets('nonaktifkan minta konfirmasi, lalu pindah ke bagian Nonaktif; bisa diaktifkan lagi',
        (tester) async {
      final repo = await openStaff(tester);
      await tester.tap(find.byKey(const Key('deactivate-m-rina')));
      await tester.pumpAndSettle();
      expect(find.text('Nonaktifkan Rina?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-deactivate')));
      await tester.pumpAndSettle();

      expect(repo.staff.single.isActive, isFalse);
      expect(find.text('Rina dinonaktifkan.'), findsOneWidget);
      expect(find.text('Kasir · Nonaktif'), findsOneWidget);
      expect(find.byKey(const Key('set-pin-m-rina')), findsNothing);

      await tester.tap(find.byKey(const Key('reactivate-m-rina')));
      await tester.pumpAndSettle();
      expect(repo.staff.single.isActive, isTrue);
      expect(find.text('Kasir · Belum ada PIN'), findsOneWidget);
    });

    testWidgets('batal di konfirmasi → tetap aktif', (tester) async {
      final repo = await openStaff(tester);
      await tester.tap(find.byKey(const Key('deactivate-m-rina')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(repo.staff.single.isActive, isTrue);
    });

    testWidgets('staf masih memegang shift terbuka → ditolak dengan pesan jelas', (tester) async {
      final repo = await openStaff(tester, failWith: StaffFailureReason.hasOpenShift);
      await tester.tap(find.byKey(const Key('deactivate-m-rina')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-deactivate')));
      await tester.pumpAndSettle();

      expect(repo.staff.single.isActive, isTrue);
      expect(find.textContaining('masih memegang shift'), findsOneWidget);
    });

    testWidgets('staf nonaktif tampil di bawah, terpisah dari yang aktif', (tester) async {
      await openStaff(tester, staff: const [_tono, _rina]);
      expect(find.text('Nonaktif'), findsOneWidget);
      expect(find.byKey(const Key('reactivate-m-tono')), findsOneWidget);
      final rinaY = tester.getTopLeft(find.byKey(const Key('staff-m-rina'))).dy;
      final tonoY = tester.getTopLeft(find.byKey(const Key('staff-m-tono'))).dy;
      expect(rinaY, lessThan(tonoY));
    });
  });
}
