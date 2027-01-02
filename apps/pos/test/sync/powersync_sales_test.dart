import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/sync/powersync_sales.dart';
import 'package:fnb_pos/sync/powersync_sync.dart';
import 'package:fnb_pos/sync/sync_schema.dart';
import 'package:fnb_pos/sync/synced_staff.dart';
import 'package:fnb_pos/features/pin_login/pin_login_repository.dart';
import 'package:powersync/powersync.dart';

const _pricing = OutletPricing(taxBps: 1000);
const _device = DeviceRegistration(
  deviceId: 'a1b2c3d4-0000-4000-8000-000000000000',
  deviceName: 'Kasir 1',
  mode: DeviceMode.pos,
  outlet: Outlet(id: 'o-1', tenantId: 't-1', name: 'Dago', pricing: _pricing),
);

/// Memakai SQLite PowerSync sungguhan (tanpa server).
void main() {
  late Directory dir;
  late PowerSyncDatabase db;
  late PowerSyncSalesRepository sales;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fnb_sales');
    db = PowerSyncDatabase(schema: syncSchema, path: '${dir.path}/t.db');
    await db.initialize();
    sales = PowerSyncSalesRepository(db, _device);
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<String> sell(int price, {PaymentMethod method = PaymentMethod.cash}) async {
    final cart = CartCubit(pricing: _pricing)..add(MenuItem(id: 'p', categoryId: 'c', name: 'Nasi', price: price));
    final receipt = await sales.savePaidOrder(PaidOrder(
      lines: cart.state.lines,
      orderType: OrderType.dineIn,
      pricing: _pricing,
      totals: cart.state.totals,
      method: method,
      tendered: method == PaymentMethod.cash ? 100000 : null,
    ));
    await cart.close();
    return receipt;
  }

  test('status sinkron dan pengaturan Cabang didengarkan lagi saat kasir berikutnya masuk', () async {
    await db.execute('INSERT INTO outlets (id, tax_bps, prices_include_tax) VALUES (?, ?, ?)', ['o-1', 1100, 0]);
    // Satu sesi dipakai selama aplikasi berjalan, termasuk setelah Kunci layar.
    final session = PowerSyncSync.forTest(db, _device).session;
    for (var login = 1; login <= 2; login++) {
      expect((await session.status.first).connected, isFalse, reason: 'login ke-$login');
      expect((await session.pricing.first).taxBps, 1100, reason: 'login ke-$login');
    }
  });

  test('kas shift tetap benar setelah pembayaran terkirim dan hilang dari perangkat (temuan UAT 24 Des)', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 200000);
    final first = await sell(30000);
    final second = await sell(33000);
    expect(first.endsWith('-0001'), isTrue);
    expect(second.endsWith('-0002'), isTrue);

    final before = await sales.currentShiftSummary();
    expect([before.openingCash, before.cashSales, before.orderCount], [200000, 69300, 2], reason: 'tidak dihitung dobel');

    // Yang dilakukan sinkron setelah terkirim bila baris tidak ikut dikirim balik.
    await db.execute('DELETE FROM payments');
    await db.execute('DELETE FROM orders');

    final cash = await sales.closeShift(countedCash: 269300);
    expect(cash.expectedCash, 269300);
    expect(cash.cashDifference, 0);
    await expectLater(sales.currentShiftSummary(), throwsA(isA<NoOpenShiftException>()));
  });

  test('shift berikutnya mulai dari nol; nomor struk tetap lanjut', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    await sell(10000);
    await sales.closeShift(countedCash: 11000);
    await sales.openShift(cashierId: 'u-2', openingCash: 50000);
    final s = await sales.currentShiftSummary();
    expect([s.openingCash, s.cashSales, s.orderCount], [50000, 0, 0]);
    expect((await sell(10000)).endsWith('-0002'), isTrue);
  });

  test('tanpa shift terbuka, order ditolak', () async {
    await expectLater(sell(10000), throwsA(isA<NoOpenShiftException>()));
  });

  test('QRIS dan void: hanya tunai yang tidak di-void masuk hitungan laci', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 100000);
    await sell(10000);
    await sell(20000, method: PaymentMethod.qrisStatic);
    await sell(30000);
    final orders = await sales.watchOrders().first;
    expect(orders.map((o) => '${o.method.label} ${o.grandTotal} ${o.items}'),
        ['Tunai 33000 1× Nasi', 'QRIS 22000 1× Nasi', 'Tunai 11000 1× Nasi']);

    await sales.voidOrder(orderId: orders.first.id, reason: 'salah input', approvedBy: 'u-bos');
    final s = await sales.currentShiftSummary();
    expect([s.cashSales, s.qrisSales, s.orderCount, s.voidCount], [11000, 22000, 2, 1]);
    expect((await sales.watchOrders().first).first.voidReason, 'salah input');
    await expectLater(sales.voidOrder(orderId: orders.first.id, reason: 'x', approvedBy: 'u-bos'),
        throwsA(isA<OrderNotVoidableException>()));

    // Yang masuk antrean kirim: tepat satu void, dengan penyetujunya.
    final crud = <CrudEntry>[];
    await for (final tx in db.getCrudTransactions()) {
      crud.addAll(tx.crud);
    }
    final voids = crud.where((e) => e.table == 'order_voids').toList();
    expect(voids.single.opData?['approved_by'], 'u-bos');
    final qris = crud.singleWhere((e) => e.table == 'payments' && e.opData?['method'] == 'qris_static');
    expect(qris.opData?['status'], 'needs_verification');
    expect(qris.opData?.containsKey('tendered'), isFalse);
    expect(crud.any((e) => const {'local_receipts', 'cash_entries', 'pin_locks'}.contains(e.table)), isFalse);

    final cash = await sales.closeShift(countedCash: 111000);
    expect(cash.cashDifference, 0);
  });

  test('struk tetap bisa dicetak ulang setelah order terkirim dan hilang dari perangkat', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    final no = await sell(30000);
    await db.execute('DELETE FROM orders');
    await db.execute('DELETE FROM payments');
    final r = (await sales.receipt(no))!;
    expect([r.receiptNo, r.outletName, r.grandTotal, r.tendered, r.change], [no, 'Dago', 33000, 100000, 67000]);
    expect(r.items.single.name, 'Nasi');
    expect(await sales.receipt('tidak-ada'), isNull);
  });

  test('lepas perangkat: ada antrean kirim terdeteksi, lalu semua data lokal terhapus', () async {
    expect(await hasPendingUploads(db), isFalse);
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    final no = await sell(30000);
    expect(await hasPendingUploads(db), isTrue);
    await db.disconnectAndClear();
    expect(await hasPendingUploads(db), isFalse);
    expect(await sales.watchOpenShift().first, isNull);
    expect(await sales.receipt(no), isNull);
    // Database yang sama dipakai lagi setelah perangkat didaftarkan ulang.
    await sales.openShift(cashierId: 'u-1', openingCash: 5000);
    expect((await sales.watchOpenShift().first)!.openingCash, 5000);
  });

  test('pengaturan pajak Cabang dibaca dari data tersinkron dan mengikuti perubahan', () async {
    final seen = <List<Object>>[];
    final sub = watchOutletPricing(db, 'o-1').listen((p) => seen
        .add([p.taxBps, p.pricesIncludeTax, p.serviceChargeBps, p.taxOnService, p.roundingUnit]));
    Future<void> settle(int n) async {
      for (var i = 0; i < 100 && seen.length < n; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }

    await settle(1);
    expect(seen, isEmpty, reason: 'belum tersinkron: nilai pendaftaran tetap dipakai');
    await db.execute(
      'INSERT INTO outlets (id, tax_bps, prices_include_tax, service_charge_bps, tax_on_service, rounding_unit) '
      "VALUES ('o-1', 1000, 0, 500, 1, 100), ('o-lain', 0, 0, 0, 0, 0)",
    );
    await settle(1);
    expect(seen.last, [1000, false, 500, true, 100]);
    await db.execute("UPDATE outlets SET tax_bps = 1100, prices_include_tax = 1, tax_on_service = 0 WHERE id = 'o-1'");
    await settle(2);
    expect(seen.last, [1100, true, 500, false, 100]);
    await sub.cancel();
  });

  test('order dari versi lama (tanpa catatan lokal) tetap tampil dan bisa di-void', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    await sell(10000);
    await db.execute('DELETE FROM local_receipts');
    final old = (await sales.watchOrders().first).single;
    await sales.voidOrder(orderId: old.id, reason: 'batal', approvedBy: 'u-bos');
    final s = await sales.currentShiftSummary();
    expect([s.cashSales, s.orderCount, s.voidCount], [0, 0, 1]);
  });

  test('kunci salah PIN bertahan walau aplikasi dibuka ulang, lalu lepas setelah 5 menit', () async {
    var now = DateTime(2026, 12, 24, 10);
    for (var i = 0; i < 4; i++) {
      expect(await SyncedPinVerifier(db, now: () => now).verify('u-1', '0000'), isFalse);
    }
    await expectLater(
        SyncedPinVerifier(db, now: () => now).verify('u-1', '0000'), throwsA(isA<PinLockedException>()));
    await expectLater(
        SyncedPinVerifier(db, now: () => now).verify('u-1', '0000'), throwsA(isA<PinLockedException>()));
    expect(await SyncedPinVerifier(db, now: () => now).verify('u-2', '0000'), isFalse, reason: 'staf lain tidak ikut');
    now = now.add(const Duration(minutes: 6));
    expect(await SyncedPinVerifier(db, now: () => now).verify('u-1', '0000'), isFalse);
  });
}
