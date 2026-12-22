import 'dart:math';

import 'package:powersync/powersync.dart';

import '../app/uuid.dart';
import '../features/device/device_registration.dart';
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
  Future<String> savePaidCashOrder(PaidCashOrder order) {
    return _db.writeTransaction((tx) async {
      final shift = await tx.getOptional(_openShiftSql, [_device.deviceId]);
      if (shift == null) throw const NoOpenShiftException();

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
      final rows = rowsForPaidCashOrder(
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
      }
      await tx.execute("UPDATE orders SET status = 'paid', paid_at = ? WHERE id = ?",
          [now.toUtc().toIso8601String(), orderId]);
      return receiptNo;
    });
  }

  static ({String sql, List<Object?> args}) _insert(String table, Map<String, Object?> values) => (
        sql: 'INSERT INTO $table (${values.keys.join(', ')}) '
            'VALUES (${List.filled(values.length, '?').join(', ')})',
        args: values.values.toList(),
      );
}
