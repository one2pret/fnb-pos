import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/device/device_registration.dart';
import 'package:fnb_pos/features/open_bill/open_bill.dart';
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
const _nasi = MenuItem(id: 'nasi', categoryId: 'makan', name: 'Nasi Goreng', price: 25000);
const _teh = MenuItem(id: 'teh', categoryId: 'minum', name: 'Es Teh', price: 8000);

/// Bill terbuka di SQLite PowerSync sungguhan (tanpa server).
void main() {
  late Directory dir;
  late PowerSyncDatabase db;
  late PowerSyncSalesRepository sales;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('fnb_bill');
    db = PowerSyncDatabase(schema: syncSchema, path: '${dir.path}/t.db');
    await db.initialize();
    sales = PowerSyncSalesRepository(db, _device);
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> addTable(String id, String name, {String? deletedAt, String outletId = 'o-1'}) => db.execute(
        'INSERT INTO dining_tables (id, tenant_id, outlet_id, name, seats, sort_order, deleted_at) '
        'VALUES (?, ?, ?, ?, 4, 0, ?)',
        [id, 't-1', outletId, name, deletedAt],
      );

  OpenBillDraft draft(List<MenuItem> items, {String? id, String label = 'Meja 1', String? tableId = 't-1'}) {
    final cart = CartCubit(pricing: _pricing);
    for (final i in items) {
      cart.add(i);
    }
    final s = cart.state;
    cart.close();
    return OpenBillDraft(
      id: id,
      label: label,
      diningTableId: tableId,
      orderType: OrderType.dineIn,
      lines: s.lines,
      grandTotal: s.totals.grandTotal,
    );
  }

  test('meja Cabang ini saja, tanpa yang dihapus, urut nomor alami', () async {
    await addTable('t-10', 'Meja 10');
    await addTable('t-2', 'Meja 2');
    await addTable('t-x', 'Meja Lama', deletedAt: '2026-12-30T00:00:00Z');
    await addTable('t-lain', 'Meja Cabang Lain', outletId: 'o-2');
    final tables = await sales.watchDiningTables().first;
    expect([for (final t in tables) t.name], ['Meja 2', 'Meja 10']);
  });

  test('simpan bill, tambah item, lalu bayar: bill hilang dan Order lunas membawa mejanya', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 100000);
    await expectLater(sales.saveOpenBill(draft([_nasi], label: 'Meja 1', tableId: 't-1')), completes);

    var bills = await sales.watchOpenBills().first;
    expect(bills.single.label, 'Meja 1');
    expect(bills.single.diningTableId, 't-1');
    expect(bills.single.itemCount, 1);
    final id = bills.single.id;

    // Meja yang sama tidak bisa dipakai bill lain.
    await expectLater(
      sales.saveOpenBill(draft([_teh], label: 'Meja 1', tableId: 't-1')),
      throwsA(isA<TableTakenException>().having((e) => e.label, 'label', 'Meja 1')),
    );

    // Tambah pesanan ke bill yang sama.
    await sales.saveOpenBill(draft([_nasi, _teh], id: id));
    bills = await sales.watchOpenBills().first;
    expect(bills.single.id, id);
    expect(bills.single.itemCount, 2);
    expect(bills.single.grandTotal, 36300); // (25.000 + 8.000) + PB1 10%

    final summary = await sales.currentShiftSummary();
    expect(summary.openBillLabels, ['Meja 1']);
    await expectLater(sales.closeShift(countedCash: 100000), throwsA(isA<ShiftHasOpenBillsException>()));

    final bill = bills.single;
    final cart = CartCubit(pricing: _pricing)..loadOpenBill(bill);
    final receiptNo = await sales.savePaidOrder(PaidOrder(
      lines: cart.state.lines,
      orderType: cart.state.orderType,
      pricing: cart.state.pricing,
      totals: cart.state.totals,
      tendered: 50000,
      target: cart.state.target,
      openBillId: cart.state.openBillId,
    ));
    await cart.close();

    expect(await sales.watchOpenBills().first, isEmpty);
    final order = await db.get('SELECT dining_table_id, status, grand_total FROM orders WHERE receipt_no = ?', [receiptNo]);
    expect(order['dining_table_id'], 't-1');
    expect(order['status'], 'paid');
    expect(order['grand_total'], 36300);
    expect((await sales.receipt(receiptNo))?.tableLabel, 'Meja 1');

    // Bill yang sama tidak bisa ditagih dua kali.
    await expectLater(
      sales.savePaidOrder(PaidOrder(
        lines: bill.lines,
        orderType: OrderType.dineIn,
        pricing: _pricing,
        totals: const OrderCalculator().calculate(pricing: _pricing, lines: const []),
        tendered: 0,
        openBillId: bill.id,
      )),
      throwsA(isA<OpenBillNotFoundException>()),
    );

    final cash = await sales.closeShift(countedCash: 136300);
    expect(cash.cashDifference, 0);
  });

  test('pindah meja dan batalkan bill', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    final id = await sales.saveOpenBill(draft([_nasi], label: 'Meja 1', tableId: 't-1'));
    await sales.saveOpenBill(draft([_teh], label: 'Pak Budi', tableId: null));

    await sales.saveOpenBill(draft([_nasi], id: id, label: 'Meja 3', tableId: 't-3'));
    var bills = await sales.watchOpenBills().first;
    expect([for (final b in bills) b.label], ['Meja 3', 'Pak Budi']);

    // Meja 1 kosong lagi setelah bill pindah.
    await expectLater(sales.saveOpenBill(draft([_teh], label: 'Meja 1', tableId: 't-1')), completes);

    await sales.cancelOpenBill(id);
    bills = await sales.watchOpenBills().first;
    expect([for (final b in bills) b.label], ['Pak Budi', 'Meja 1']);
    await expectLater(sales.cancelOpenBill(id), throwsA(isA<OpenBillNotFoundException>()));
  });

  test('tanpa Shift terbuka bill tidak bisa disimpan', () async {
    await expectLater(sales.saveOpenBill(draft([_nasi])), throwsA(isA<NoOpenShiftException>()));
  });
}
