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
    final order = await db.get('SELECT id, dining_table_id, status, grand_total FROM orders WHERE receipt_no = ?', [receiptNo]);
    expect(order['dining_table_id'], 't-1');
    expect(order['status'], 'paid');
    expect(order['grand_total'], 36300);
    // Bill tidak dihapus: ditandai lunas dan menunjuk Order-nya, lalu dikirim ke server.
    final paidBill = await db.get('SELECT status, paid_order_id, closed_at FROM open_bills WHERE id = ?', [id]);
    expect(paidBill['status'], 'paid');
    expect(paidBill['paid_order_id'], order['id']);
    expect(paidBill['closed_at'], isNotNull);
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
    // Bill batal tetap tercatat (untuk owner), tidak dihapus.
    expect((await db.get('SELECT status FROM open_bills WHERE id = ?', [id]))['status'], 'cancelled');
    await expectLater(sales.saveOpenBill(draft([_teh], id: id)), throwsA(isA<OpenBillNotFoundException>()));
  });

  test('bill masuk antrean kirim ke server dengan Cabang, Perangkat, dan Shift; bayar dikirim setelah Order', () async {
    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    final shiftId = (await db.get('SELECT id FROM shifts'))['id'];
    final id = await sales.saveOpenBill(draft([_nasi], label: 'Meja 1', tableId: 't-1'));
    final bill = (await sales.watchOpenBills().first).single;
    final cart = CartCubit(pricing: _pricing)..loadOpenBill(bill);
    await sales.savePaidOrder(PaidOrder(
      lines: cart.state.lines,
      orderType: cart.state.orderType,
      pricing: cart.state.pricing,
      totals: cart.state.totals,
      tendered: 30000,
      target: cart.state.target,
      openBillId: cart.state.openBillId,
    ));
    await cart.close();

    final crud = (await db.getCrudBatch(limit: 1000))!.crud;
    final billOps = [for (final e in crud) if (e.table == 'open_bills') e];
    expect(billOps, hasLength(2));
    expect(billOps.first.op, UpdateType.put);
    expect(billOps.first.id, id);
    expect(billOps.first.opData, containsPair('tenant_id', 't-1'));
    expect(billOps.first.opData, containsPair('outlet_id', 'o-1'));
    expect(billOps.first.opData, containsPair('device_id', _device.deviceId));
    expect(billOps.first.opData, containsPair('shift_id', shiftId));
    expect(billOps.first.opData, containsPair('status', 'open'));
    expect(billOps.first.opData, containsPair('order_type', 'dine_in'));
    expect(billOps.last.op, UpdateType.patch);
    expect(billOps.last.opData, containsPair('status', 'paid'));
    // Urutan antrean: Order dibuat dan dilunasi lebih dulu, baru bill ditandai lunas.
    final orderPaid = crud.lastIndexWhere((e) => e.table == 'orders' && e.opData?['status'] == 'paid');
    expect(orderPaid, greaterThan(-1));
    expect(crud.indexOf(billOps.last), greaterThan(orderPaid));
    expect([for (final e in crud) e.op], isNot(contains(UpdateType.delete)));
  });

  test('bill dari tablet lain di Cabang ini terlihat, memakai meja, dan bisa dibayar di sini', () async {
    // Baris seperti yang datang dari server (tablet lain, Shift lain).
    Future<void> synced(String id, String outletId, String label, String? tableId, {String status = 'open'}) =>
        db.execute(
          'INSERT INTO open_bills (id, tenant_id, outlet_id, device_id, shift_id, dining_table_id, label, order_type, '
          'status, grand_total, content, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            id, 't-1', outletId, 'tablet-lain', 'shift-lain', tableId, label, 'dine_in', status, 27500,
            '{"v":1,"lines":[{"product_id":"nasi","category_id":"makan","product_name":"Nasi Goreng","base_price":25000,"qty":1,"modifiers":[]}]}',
            '2026-12-31T01:00:00Z', '2026-12-31T01:00:00Z',
          ],
        );
    await synced('b-lain', 'o-1', 'Meja 2', 't-2');
    await synced('b-cabang-lain', 'o-2', 'Meja X', null);
    await synced('b-lunas', 'o-1', 'Meja 9', 't-9', status: 'paid');

    await sales.openShift(cashierId: 'u-1', openingCash: 0);
    final bills = await sales.watchOpenBills().first;
    expect([for (final b in bills) b.label], ['Meja 2']);
    expect(bills.single.lines.single.item.name, 'Nasi Goreng');

    await expectLater(
      sales.saveOpenBill(draft([_teh], label: 'Meja 2', tableId: 't-2')),
      throwsA(isA<TableTakenException>()),
    );
    // Bill dari Shift tablet lain tidak menahan tutup Shift di tablet ini.
    expect((await sales.currentShiftSummary()).openBillLabels, isEmpty);

    final cart = CartCubit(pricing: _pricing)..loadOpenBill(bills.single);
    await sales.savePaidOrder(PaidOrder(
      lines: cart.state.lines,
      orderType: cart.state.orderType,
      pricing: cart.state.pricing,
      totals: cart.state.totals,
      tendered: 30000,
      target: cart.state.target,
      openBillId: cart.state.openBillId,
    ));
    await cart.close();
    expect(await sales.watchOpenBills().first, isEmpty);
    expect((await db.get("SELECT status FROM open_bills WHERE id = 'b-lain'"))['status'], 'paid');
    expect((await db.get("SELECT device_id FROM orders WHERE dining_table_id = 't-2'"))['device_id'], _device.deviceId);
  });

  test('tanpa Shift terbuka bill tidak bisa disimpan', () async {
    await expectLater(sales.saveOpenBill(draft([_nasi])), throwsA(isA<NoOpenShiftException>()));
  });
}
