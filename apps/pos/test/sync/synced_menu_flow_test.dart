import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/app/app.dart';
import 'package:fnb_pos/app/sample_data.dart';
import 'package:fnb_pos/features/daily_sales/daily_sales_repository.dart';
import 'package:fnb_pos/features/device/device_auth.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/device/device_registry.dart';
import 'package:fnb_pos/features/device/device_store.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/owner_login/owner_auth_repository.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:fnb_pos/features/sales/open_shift_page.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/features/shift_monitor/shift_monitor_repository.dart';
import 'package:fnb_pos/features/staff_pin/staff_repository.dart';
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
    final sales = InMemorySalesRepository();
    var opened = 0;
    final server = ServerServices(
      ownerAuth: InMemoryOwnerAuthRepository(const {}),
      outlets: InMemoryOutletRepository(const [_dago]),
      devices: InMemoryDeviceRegistry(),
      deviceStore: InMemoryDeviceRegistrationStore(),
      deviceAuth: InMemoryDeviceAuth(),
      openSync: (_) async {
        opened++;
        return SyncSession(
          menu: synced,
          cashiers: const InMemoryCashierDirectory([
            Cashier(userId: 'u-asli', name: 'Budi Asli', roleLabel: 'Kasir'),
            Cashier(userId: 'u-bos', name: 'Sari Asli', roleLabel: 'Manager'),
          ]),
          pins: const InMemoryPinVerifier({'u-asli': '4821', 'u-bos': '9753'}),
          sales: sales,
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
    expect(find.text('Tidak ada shift terbuka di perangkat ini.'), findsOneWidget);
    expect(find.text('Rina'), findsNothing);
    await tester.tap(find.byKey(const Key('cashier-u-asli')));
    await tester.pumpAndSettle();
    for (final d in '4821'.split('')) {
      await tester.tap(find.byKey(Key('pin-key-$d')));
      await tester.pumpAndSettle();
    }

    expect(opened, 1);
    // Belum ada Shift → kasir mengisi modal awal dulu, baru bisa berjualan.
    expect(find.text('Nasi Goreng Server'), findsNothing);
    await tester.enterText(find.byKey(const Key('opening-cash')), '200000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('open-shift')));
    await tester.pumpAndSettle();

    expect(find.text('Nasi Goreng Server'), findsOneWidget, reason: 'menu dari database tersinkron, bukan contoh');
    expect(find.text('Nasi Goreng'), findsNothing);
    expect(find.text(formatRupiah(25000)), findsOneWidget);
    expect(find.text('Tersinkron baru saja'), findsOneWidget);

    // Owner mengubah harga di server → data tersinkron → layar ikut berubah tanpa restart.
    synced.push(_menuWithPrice(27000));
    await tester.pumpAndSettle();
    expect(find.text(formatRupiah(27000)), findsOneWidget);
    expect(find.text(formatRupiah(25000)), findsNothing);

    // Sinyal putus: mula-mula "Menyambung…", lalu "Offline" bila tidak kembali; menu tetap ada.
    status.add(SyncSnapshot(connected: false, lastSyncedAt: DateTime.now()));
    await tester.pumpAndSettle();
    expect(find.text('Menyambung…'), findsOneWidget);
    expect(find.textContaining('Offline'), findsNothing);
    await tester.pump(reconnectGrace);
    expect(find.textContaining('Offline'), findsOneWidget);
    expect(find.text('Nasi Goreng Server'), findsOneWidget);

    // Bayar tunai saat offline: gagal simpan → tidak dianggap lunas; lalu berhasil → tersimpan sekali.
    await tester.tap(find.text('Nasi Goreng Server'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Bayar'));
    await tester.pumpAndSettle();
    sales.failSaves = true;
    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-failed')), findsOneWidget);
    expect(find.text('Pembayaran Berhasil'), findsNothing);
    expect(sales.orders, isEmpty);

    sales.failSaves = false;
    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();
    expect(find.text('Pembayaran Berhasil'), findsOneWidget);
    expect(find.text('No. TEST01-20261222-0001'), findsOneWidget);
    expect(sales.orders.single.totals.grandTotal, 29700); // 27.000 + PB1 10%
    expect(sales.orders.single.tendered, 29700);
    await tester.tap(find.byKey(const Key('show-receipt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('receipt-paper')), findsOneWidget);
    expect(find.textContaining('Kasir: Budi Asli'), findsOneWidget);
    expect(find.textContaining('SALINAN'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('done-button')));
    await tester.pumpAndSettle();
    expect(find.text('Nasi Goreng Server'), findsOneWidget, reason: 'keranjang kosong, hanya kartu menu');

    // Order kedua dibayar QRIS: tidak meminta uang diterima.
    await tester.tap(find.text('Nasi Goreng Server'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Bayar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QRIS'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('amount-received-field')), findsNothing);
    await tester.tap(find.text('Sudah dibayar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('qris-pending-note')), findsOneWidget);
    expect(sales.orders.last.method, PaymentMethod.qrisStatic);
    expect(sales.orders.last.tendered, isNull);
    await tester.tap(find.byKey(const Key('done-button')));
    await tester.pumpAndSettle();

    // Order ketiga tunai lalu di-void: butuh alasan dan PIN manager, bukan PIN kasir.
    await tester.tap(find.text('Nasi Goreng Server'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Bayar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-payment-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('done-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shift-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat & void'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('void-order-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('approver-u-asli')), findsNothing, reason: 'kasir tidak boleh menyetujui');
    await tester.enterText(find.byKey(const Key('void-reason')), 'salah input');
    await tester.enterText(find.byKey(const Key('void-pin')), '4821');
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-void')));
    await tester.pumpAndSettle();
    expect(find.text('PIN manager salah.'), findsOneWidget);
    expect(sales.voidApprovedBy, isNull);
    await tester.enterText(find.byKey(const Key('void-pin')), '9753');
    await tester.pump();
    await tester.tap(find.byKey(const Key('confirm-void')));
    await tester.pumpAndSettle();
    expect(sales.voidApprovedBy, 'u-bos');
    expect(find.text('Di-void: salah input'), findsOneWidget);
    expect(find.byKey(const Key('void-order-3')), findsNothing);
    // Cetak ulang dari riwayat: ditandai salinan, dan order batal tidak bisa disangka lunas.
    await tester.tap(find.byKey(const Key('receipt-order-3')));
    await tester.pumpAndSettle();
    expect(find.textContaining('*** SALINAN ***'), findsOneWidget);
    expect(find.textContaining('*** VOID / BATAL ***'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Tutup Shift: angka sistem baru tampil setelah kasir menghitung; selisih wajib diberi alasan.
    await tester.tap(find.byKey(const Key('shift-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutup Shift'));
    await tester.pumpAndSettle();
    expect(find.text('Seharusnya di laci'), findsNothing);
    await tester.enterText(find.byKey(const Key('counted-cash')), '229000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('review-shift')));
    await tester.pumpAndSettle();
    expect(find.text(formatRupiah(229700, symbol: true)), findsOneWidget); // 200.000 + 29.700; QRIS dan void tidak masuk laci
    expect(find.text('Order di-void'), findsOneWidget);
    expect(find.text('QRIS (tidak masuk laci)'), findsOneWidget);
    expect(find.text('Kurang ${formatRupiah(700, symbol: true)}'), findsOneWidget);
    await tester.tap(find.byKey(const Key('close-shift')));
    await tester.pumpAndSettle();
    expect(find.text('Shift ditutup'), findsNothing, reason: 'alasan selisih belum diisi');
    await tester.enterText(find.byKey(const Key('close-note')), 'receh kurang');
    await tester.pump();
    await tester.tap(find.byKey(const Key('close-shift')));
    await tester.pumpAndSettle();
    expect(find.text('Shift ditutup'), findsOneWidget);
    expect(sales.closeNote, 'receh kurang');
    await tester.tap(find.byKey(const Key('close-shift-done')));
    await tester.pumpAndSettle();
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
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

  testWidgets('shift kasir lain masih terbuka → tidak bisa berjualan di shift itu', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: ShiftGate(
        sales: InMemorySalesRepository(
          shift: OpenShift(id: 's', cashierId: 'u-lain', openingCash: 0, openedAt: DateTime(2026, 12, 23)),
        ),
        cashierId: 'u-asli',
        cashierName: 'Budi',
        outletName: 'Dago',
        onLogout: () {},
        child: const Text('LAYAR ORDER'),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('LAYAR ORDER'), findsNothing);
    expect(find.byKey(const Key('other-cashier-shift')), findsOneWidget);
  });

  testWidgets('HP terdaftar: owner masuk dari layar PIN, pantau shift, keluar menghapus sesi', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ownerAuth = InMemoryOwnerAuthRepository({'owner@warung-a.id': 'rahasia123'});
    await tester.pumpWidget(PosApp(
      outletName: sampleOutletName,
      outletPricing: sampleOutletPricing,
      menuRepository: const InMemoryMenuRepository(sampleMenu),
      cashierDirectory: const InMemoryCashierDirectory(sampleCashiers),
      pinVerifier: const InMemoryPinVerifier(samplePins),
      server: ServerServices(
        ownerAuth: InMemoryOwnerAuthRepository(const {}),
        outlets: InMemoryOutletRepository(const [_dago]),
        devices: InMemoryDeviceRegistry(),
        deviceStore: InMemoryDeviceRegistrationStore(),
        deviceAuth: InMemoryDeviceAuth(),
        ownerArea: OwnerArea(
          auth: ownerAuth,
          outlets: InMemoryOutletRepository(const [_dago]),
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
        outlet: _dago,
        credentials: DeviceCredentials(email: 'device-d-1@devices.invalid', password: 'x'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('owner-area')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('owner-area')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner-email')), 'owner@warung-a.id');
    await tester.enterText(find.byKey(const Key('owner-password')), 'rahasia123');
    await tester.tap(find.byKey(const Key('owner-login-submit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pantau shift'));
    await tester.pumpAndSettle();
    expect(find.text('Masih terbuka (0)'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(ownerAuth.signedInEmail, 'owner@warung-a.id');
    await tester.tap(find.byKey(const Key('owner-sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Siapa yang bertugas?'), findsOneWidget);
    expect(ownerAuth.signedInEmail, isNull);
  });
}
