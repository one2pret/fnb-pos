import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/outlets/outlet_repository.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:fnb_pos/sync/powersync_sales.dart';
import 'package:fnb_pos/sync/sync_schema.dart';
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

  Future<String> sell(int price) async {
    final cart = CartCubit(pricing: _pricing)..add(MenuItem(id: 'p', categoryId: 'c', name: 'Nasi', price: price));
    final receipt = await sales.savePaidCashOrder(PaidCashOrder(
      lines: cart.state.lines,
      orderType: OrderType.dineIn,
      pricing: _pricing,
      totals: cart.state.totals,
      tendered: 100000,
    ));
    await cart.close();
    return receipt;
  }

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
}
