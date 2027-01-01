import 'dart:convert';
import 'dart:math';

import 'package:fnb_core/fnb_core.dart';
import 'package:powersync/powersync.dart';

import '../app/uuid.dart';
import '../features/device/device_registration.dart';
import '../features/open_bill/open_bill.dart';
import '../features/order/cart_cubit.dart';
import '../features/receipt/receipt.dart';
import '../features/sales/order_rows.dart';
import '../features/sales/sales_repository.dart';

/// Shift dan Order di SQLite lokal. Tiap Order ditulis dalam satu transaksi:
/// tersimpan lengkap atau tidak sama sekali, walau aplikasi mati di tengah jalan.
class PowerSyncSalesRepository implements SalesRepository {
  PowerSyncSalesRepository(this._db, this._device);

  final PowerSyncDatabase _db;
  final DeviceRegistration _device;

  static const _openShiftSql =
      "SELECT id, cashier_id, opening_cash, opened_at FROM shifts WHERE device_id = ? AND status = 'open' LIMIT 1";

  @override
  Stream<OpenShift?> watchOpenShift() =>
      _db.onChange(const ['shifts'], triggerImmediately: true).asyncMap((_) async {
        final row = await _db.getOptional(_openShiftSql, [_device.deviceId]);
        if (row == null) return null;
        return OpenShift(
          id: row['id'] as String,
          cashierId: row['cashier_id'] as String,
          openingCash: row['opening_cash'] as int,
          openedAt: DateTime.tryParse('${row['opened_at']}') ?? DateTime.now(),
        );
      });

  @override
  Future<void> openShift({required String cashierId, required int openingCash}) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.writeTransaction((tx) async {
      // Ketuk dua kali tidak boleh membuat dua Shift.
      if (await tx.getOptional(_openShiftSql, [_device.deviceId]) != null) return;
      final insert = _insert('shifts', {
        'id': newUuidV4(),
        'tenant_id': _device.outlet.tenantId,
        'outlet_id': _device.outlet.id,
        'device_id': _device.deviceId,
        'cashier_id': cashierId,
        'status': 'open',
        'opening_cash': openingCash,
        'opened_at': now,
        'created_at': now,
      });
      await tx.execute(insert.sql, insert.args);
    });
  }

  @override
  Future<String> savePaidOrder(PaidOrder order) {
    return _db.writeTransaction((tx) async {
      final shift = await tx.getOptional(_openShiftSql, [_device.deviceId]);
      if (shift == null) throw const NoOpenShiftException();
      // Bill yang dilunasi keluar dari daftar bill terbuka bersamaan dengan Order lunas tersimpan:
      // tidak pernah tertagih dua kali di perangkat ini, dan tidak pernah hilang tanpa Order.
      final billId = order.openBillId;
      if (billId != null && await tx.getOptional(_openBillByIdSql, [billId]) == null) {
        throw const OpenBillNotFoundException();
      }

      final now = DateTime.now();
      final code = deviceReceiptCode(_device.deviceId);
      final prefix = formatReceiptNo(deviceCode: code, date: now, sequence: 0);
      final day = prefix.substring(0, prefix.length - 4);
      // Order dari Shift yang sudah ditutup tidak lagi ada di perangkat, jadi urutan harian
      // disimpan di tabel lokal sendiri, bukan dihitung dari jumlah order.
      final counter = await tx.getOptional('SELECT last FROM receipt_counters WHERE id = ?', [day]);
      final seen = await tx.get(
        'SELECT coalesce(max(CAST(substr(receipt_no, ?) AS INTEGER)), 0) AS last FROM orders WHERE receipt_no LIKE ?',
        [day.length + 1, '$day%'],
      );
      final sequence = max((counter?['last'] as int?) ?? 0, seen['last'] as int) + 1;
      if (counter == null) {
        await tx.execute('INSERT INTO receipt_counters (id, last) VALUES (?, ?)', [day, sequence]);
      } else {
        await tx.execute('UPDATE receipt_counters SET last = ? WHERE id = ?', [sequence, day]);
      }

      final receiptNo = formatReceiptNo(deviceCode: code, date: now, sequence: sequence);
      final orderId = newUuidV4();
      final rows = rowsForPaidOrder(
        order: order,
        orderId: orderId,
        receiptNo: receiptNo,
        tenantId: _device.outlet.tenantId,
        outletId: _device.outlet.id,
        deviceId: _device.deviceId,
        shiftId: shift['id'] as String,
        now: now,
        newId: newUuidV4,
      );
      for (final row in rows) {
        final insert = _insert(row.table, row.values);
        await tx.execute(insert.sql, insert.args);
        if (row.table == 'payments' && order.method == PaymentMethod.cash) {
          await tx.execute('INSERT INTO cash_entries (id, shift_id, order_id, amount) VALUES (?, ?, ?, ?)',
              [row.values['id'], row.values['shift_id'], row.values['order_id'], row.values['amount']]);
        }
      }
      await tx.execute("UPDATE orders SET status = 'paid', paid_at = ? WHERE id = ?",
          [now.toUtc().toIso8601String(), orderId]);
      // Sesudah Order lunas, supaya di antrean kirim Order sampai server lebih dulu (bill lunas menunjuk Order).
      if (billId != null) {
        final at = now.toUtc().toIso8601String();
        await tx.execute(
          "UPDATE open_bills SET status = 'paid', paid_order_id = ?, closed_at = ?, updated_at = ? WHERE id = ?",
          [orderId, at, at, billId],
        );
      }
      await tx.execute(
        'INSERT INTO local_receipts (id, shift_id, receipt_no, method, grand_total, items, created_at, content) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          orderId,
          shift['id'],
          receiptNo,
          order.method.dbValue,
          order.totals.grandTotal,
          order.itemsSummary,
          now.toUtc().toIso8601String(),
          jsonEncode(ReceiptData.fromOrder(
            order,
            outletName: _device.outlet.name,
            receiptNo: receiptNo,
            at: now,
          ).toJson()),
        ],
      );
      return receiptNo;
    });
  }

  @override
  Future<ReceiptData?> receipt(String receiptNo) async {
    final row = await _db.getOptional('SELECT content FROM local_receipts WHERE receipt_no = ?', [receiptNo]);
    final content = row?['content'] as String?;
    if (content == null) return null;
    return ReceiptData.fromJson(jsonDecode(content) as Map<String, dynamic>);
  }

  /// Order tersinkron tanpa catatan lokal hanya berasal dari versi aplikasi sebelum riwayat ada,
  /// yang semuanya tunai.
  static const _historySql = '''
SELECT r.id AS id, r.receipt_no AS receipt_no, r.method AS method, r.grand_total AS grand_total,
       r.items AS items, r.created_at AS created_at, r.void_reason AS void_reason
  FROM local_receipts r WHERE r.shift_id = ?
UNION ALL
SELECT o.id, o.receipt_no, 'cash', o.grand_total, '', o.created_at, NULL
  FROM orders o WHERE o.shift_id = ? AND o.status = 'paid' AND o.id NOT IN (SELECT id FROM local_receipts)
ORDER BY receipt_no DESC''';

  @override
  Stream<List<SoldOrder>> watchOrders() => _db
          .onChange(const ['shifts', 'orders', 'local_receipts'], triggerImmediately: true)
          .asyncMap((_) async {
        final shift = await _db.getOptional(_openShiftSql, [_device.deviceId]);
        if (shift == null) return const <SoldOrder>[];
        return [
          for (final r in await _db.getAll(_historySql, [shift['id'], shift['id']]))
            SoldOrder(
              id: r['id'] as String,
              receiptNo: r['receipt_no'] as String,
              grandTotal: r['grand_total'] as int,
              method: PaymentMethod.fromDb(r['method']),
              at: DateTime.tryParse('${r['created_at']}') ?? DateTime.now(),
              items: (r['items'] as String?) ?? '',
              voidReason: r['void_reason'] as String?,
            ),
        ];
      });

  @override
  Future<void> voidOrder({required String orderId, required String reason, required String approvedBy}) {
    return _db.writeTransaction((tx) async {
      final shift = await tx.getOptional(_openShiftSql, [_device.deviceId]);
      if (shift == null) throw const OrderNotVoidableException();
      final matches = [
        for (final r in await tx.getAll(_historySql, [shift['id'], shift['id']]))
          if (r['id'] == orderId && r['void_reason'] == null) r,
      ];
      if (matches.isEmpty) throw const OrderNotVoidableException();
      final o = matches.single;
      final insert = _insert('order_voids', {
        'id': newUuidV4(),
        'tenant_id': _device.outlet.tenantId,
        'outlet_id': _device.outlet.id,
        'order_id': orderId,
        'reason': reason,
        'approved_by': approvedBy,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      await tx.execute(insert.sql, insert.args);
      final known = await tx.getOptional('SELECT id FROM local_receipts WHERE id = ?', [orderId]);
      if (known == null) {
        await tx.execute(
          'INSERT INTO local_receipts (id, shift_id, receipt_no, method, grand_total, items, created_at) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
          [orderId, shift['id'], o['receipt_no'], o['method'], o['grand_total'], o['items'], o['created_at']],
        );
      }
      await tx.execute('UPDATE local_receipts SET void_reason = ? WHERE id = ?', [reason, orderId]);
    });
  }

  /// Gabungan catatan lokal dan data tersinkron, tanpa dobel (UNION menurut id): catatan lokal bertahan
  /// setelah pengiriman, data tersinkron menutup kasus database lokal dibuat ulang.
  static const _summarySql = '''
SELECT s.id AS id, s.opening_cash AS opening_cash,
  (SELECT coalesce(sum(amount), 0) FROM (
    SELECT e.id, e.order_id, e.amount FROM cash_entries e WHERE e.shift_id = s.id
    UNION
    SELECT p.id, p.order_id, p.amount FROM payments p
      WHERE p.shift_id = s.id AND p.method = 'cash' AND p.status = 'succeeded')
    WHERE order_id NOT IN (SELECT id FROM local_receipts WHERE void_reason IS NOT NULL)) AS cash_sales,
  (SELECT coalesce(sum(r.grand_total), 0) FROM local_receipts r
    WHERE r.shift_id = s.id AND r.method = 'qris_static' AND r.void_reason IS NULL) AS qris_sales,
  (SELECT count(*) FROM (
    SELECT e.order_id AS id FROM cash_entries e WHERE e.shift_id = s.id
    UNION
    SELECT r.id FROM local_receipts r WHERE r.shift_id = s.id
    UNION
    SELECT o.id FROM orders o WHERE o.shift_id = s.id AND o.status = 'paid')
    WHERE id NOT IN (SELECT id FROM local_receipts WHERE void_reason IS NOT NULL)) AS order_count,
  (SELECT count(*) FROM local_receipts r WHERE r.shift_id = s.id AND r.void_reason IS NOT NULL) AS void_count,
  (SELECT group_concat(label, char(10)) FROM (SELECT b.label FROM open_bills b
    WHERE b.shift_id = s.id AND b.status = 'open' ORDER BY b.created_at)) AS open_bills
FROM shifts s WHERE s.device_id = ? AND s.status = 'open' LIMIT 1''';

  static ShiftSummary _summary(Map<String, Object?> row) => ShiftSummary(
        openingCash: row['opening_cash'] as int,
        cashSales: row['cash_sales'] as int,
        qrisSales: row['qris_sales'] as int,
        orderCount: row['order_count'] as int,
        voidCount: row['void_count'] as int,
        openBillLabels: switch (row['open_bills']) {
          final String labels when labels.isNotEmpty => labels.split('\n'),
          _ => const [],
        },
      );

  @override
  Future<ShiftSummary> currentShiftSummary() async {
    final row = await _db.getOptional(_summarySql, [_device.deviceId]);
    if (row == null) throw const NoOpenShiftException();
    return _summary(row);
  }

  @override
  Future<ShiftCash> closeShift({required int countedCash, String note = ''}) {
    // Dihitung ulang di dalam transaksi supaya memakai data terakhir.
    return _db.writeTransaction((tx) async {
      final row = await tx.getOptional(_summarySql, [_device.deviceId]);
      if (row == null) throw const NoOpenShiftException();
      final s = _summary(row);
      if (s.openBillLabels.isNotEmpty) throw ShiftHasOpenBillsException(s.openBillLabels);
      final cash = calculateShiftCash(openingCash: s.openingCash, cashSales: s.cashSales, countedCash: countedCash);
      await tx.execute(
        "UPDATE shifts SET status = 'closed', expected_cash = ?, counted_cash = ?, cash_difference = ?, "
        'close_note = ?, closed_at = ? WHERE id = ?',
        [
          cash.expectedCash,
          cash.countedCash,
          cash.cashDifference,
          note.isEmpty ? null : note,
          DateTime.now().toUtc().toIso8601String(),
          row['id'],
        ],
      );
      return cash;
    });
  }

  static const _tablesSql = '''
SELECT t.id AS id, t.name AS name, t.seats AS seats, t.sort_order AS sort_order, a.name AS area_name
  FROM dining_tables t
  LEFT JOIN table_areas a ON a.id = t.area_id AND a.deleted_at IS NULL
 WHERE t.outlet_id = ? AND t.deleted_at IS NULL''';

  @override
  Stream<List<DiningTable>> watchDiningTables() =>
      _db.onChange(const ['dining_tables', 'table_areas'], triggerImmediately: true).asyncMap((_) async {
        final tables = [
          for (final r in await _db.getAll(_tablesSql, [_device.outlet.id]))
            DiningTable(
              id: r['id'] as String,
              name: (r['name'] as String?) ?? '',
              areaName: r['area_name'] as String?,
              seats: (r['seats'] as int?) ?? 4,
              sortOrder: (r['sort_order'] as int?) ?? 0,
            ),
        ];
        return sortDiningTables(tables);
      });

  /// Semua bill terbuka di Cabang ini, dari tablet mana pun (tersinkron dari server).
  static const _billsSql = '''
SELECT b.id AS id, b.label AS label, b.dining_table_id AS dining_table_id, b.order_type AS order_type,
       b.grand_total AS grand_total, b.content AS content, b.created_at AS created_at
  FROM open_bills b
 WHERE b.outlet_id = ? AND b.status = 'open'
 ORDER BY b.created_at''';

  static const _openBillByIdSql = "SELECT id FROM open_bills WHERE id = ? AND status = 'open'";

  static String _orderTypeDb(OrderType type) => switch (type) {
        OrderType.dineIn => 'dine_in',
        OrderType.takeaway => 'takeaway',
      };

  static OpenBill _bill(Map<String, Object?> r) {
    final content = openBillContentFromJson(jsonDecode(r['content'] as String) as Map<String, dynamic>);
    return OpenBill(
      id: r['id'] as String,
      label: r['label'] as String,
      diningTableId: r['dining_table_id'] as String?,
      orderType: r['order_type'] == 'takeaway' ? OrderType.takeaway : OrderType.dineIn,
      lines: content.lines,
      discount: content.discount,
      grandTotal: (r['grand_total'] as int?) ?? 0,
      openedAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ?? DateTime.now(),
    );
  }

  @override
  Stream<List<OpenBill>> watchOpenBills() =>
      _db.onChange(const ['open_bills'], triggerImmediately: true).asyncMap((_) async => [
            for (final r in await _db.getAll(_billsSql, [_device.outlet.id])) _bill(r),
          ]);

  @override
  Future<String> saveOpenBill(OpenBillDraft draft) {
    return _db.writeTransaction((tx) async {
      final shift = await tx.getOptional(_openShiftSql, [_device.deviceId]);
      if (shift == null) throw const NoOpenShiftException();
      if (draft.id case final id?) {
        if (await tx.getOptional(_openBillByIdSql, [id]) == null) throw const OpenBillNotFoundException();
      }
      // Bill terbuka dari semua tablet Cabang ini yang sudah tersinkron.
      if (draft.diningTableId case final tableId?) {
        final taken = await tx.getOptional(
          "SELECT label FROM open_bills WHERE outlet_id = ? AND status = 'open' AND dining_table_id = ? AND id IS NOT ?",
          [_device.outlet.id, tableId, draft.id],
        );
        if (taken != null) throw TableTakenException(taken['label'] as String);
      }
      final now = DateTime.now().toUtc().toIso8601String();
      final content = jsonEncode(openBillContentToJson(lines: draft.lines, discount: draft.discount));
      final id = draft.id;
      if (id != null) {
        await tx.execute(
          'UPDATE open_bills SET label = ?, dining_table_id = ?, order_type = ?, grand_total = ?, content = ?, '
          'updated_at = ? WHERE id = ?',
          [draft.label, draft.diningTableId, _orderTypeDb(draft.orderType), draft.grandTotal, content, now, id],
        );
        return id;
      }
      final newId = newUuidV4();
      final insert = _insert('open_bills', {
        'id': newId,
        'tenant_id': _device.outlet.tenantId,
        'outlet_id': _device.outlet.id,
        'device_id': _device.deviceId,
        'shift_id': shift['id'],
        'dining_table_id': draft.diningTableId,
        'label': draft.label,
        'order_type': _orderTypeDb(draft.orderType),
        'status': 'open',
        'grand_total': draft.grandTotal,
        'content': content,
        'created_at': now,
        'updated_at': now,
      });
      await tx.execute(insert.sql, insert.args);
      return newId;
    });
  }

  @override
  Future<void> cancelOpenBill(String id) {
    return _db.writeTransaction((tx) async {
      if (await tx.getOptional(_openBillByIdSql, [id]) == null) throw const OpenBillNotFoundException();
      // Tidak dihapus: bill batal tetap tercatat di server (bisa dilihat owner).
      final now = DateTime.now().toUtc().toIso8601String();
      await tx.execute(
        "UPDATE open_bills SET status = 'cancelled', closed_at = ?, updated_at = ? WHERE id = ?",
        [now, now, id],
      );
    });
  }

  static ({String sql, List<Object?> args}) _insert(String table, Map<String, Object?> values) => (
        sql: 'INSERT INTO $table (${values.keys.join(', ')}) '
            'VALUES (${List.filled(values.length, '?').join(', ')})',
        args: values.values.toList(),
      );
}
