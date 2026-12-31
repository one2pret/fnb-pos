import 'package:fnb_core/fnb_core.dart';

import '../order/cart_cubit.dart';
import 'sales_repository.dart';

/// Satu baris yang akan ditulis: nama tabel + kolom.
typedef TableRow = ({String table, Map<String, Object?> values});

/// Menyusun baris database untuk satu Order lunas, dengan urutan yang diwajibkan server
/// (migrasi 0003): order 'open' → baris → modifier → pembayaran. Setelah itu order diubah
/// ke 'paid' oleh pemanggil. Boolean ditulis 0/1 (SQLite).
List<TableRow> rowsForPaidOrder({
  required PaidOrder order,
  required String orderId,
  required String receiptNo,
  required String tenantId,
  required String outletId,
  required String deviceId,
  required String shiftId,
  required DateTime now,
  required String Function() newId,
}) {
  final t = order.totals;
  final p = order.pricing;
  final at = now.toUtc().toIso8601String();
  final scope = {'tenant_id': tenantId, 'outlet_id': outletId};
  final rows = <TableRow>[
    (
      table: 'orders',
      values: {
        'id': orderId,
        ...scope,
        'shift_id': shiftId,
        'device_id': deviceId,
        'receipt_no': receiptNo,
        'order_type': switch (order.orderType) { OrderType.dineIn => 'dine_in', OrderType.takeaway => 'takeaway' },
        'status': 'open',
        if (order.target case final target?)
          if (target.diningTableId case final tableId?) 'dining_table_id': tableId else 'note': 'Bill: ${target.label}',
        'tax_bps': p.taxBps,
        'prices_include_tax': p.pricesIncludeTax ? 1 : 0,
        'service_charge_bps': p.serviceChargeBps,
        'tax_on_service': p.taxOnService ? 1 : 0,
        'rounding_unit': p.roundingUnit,
        if (order.discount case final d? when t.orderDiscount > 0) ...{
          'order_discount_type': d.dbType,
          'order_discount_value': d.dbValue,
          'discount_reason': d.reason,
          'discount_approved_by': d.approvedBy,
        },
        'subtotal': t.subtotal,
        'order_discount': t.orderDiscount,
        'discounted_subtotal': t.discountedSubtotal,
        'service_charge': t.serviceCharge,
        'tax_base': t.taxBase,
        'tax': t.tax,
        'total_before_rounding': t.totalBeforeRounding,
        'rounding': t.rounding,
        'grand_total': t.grandTotal,
        'created_at': at,
      },
    ),
  ];
  for (var i = 0; i < order.lines.length; i++) {
    final line = order.lines[i];
    final lineTotals = t.lines[i];
    final lineId = newId();
    rows.add((
      table: 'order_lines',
      values: {
        'id': lineId,
        ...scope,
        'order_id': orderId,
        'product_id': line.item.id,
        'variant_id': line.variant?.id,
        'name': line.name,
        'unit_price': line.unitPrice,
        'qty': line.qty,
        'gross': lineTotals.gross,
        'line_discount': lineTotals.lineDiscount,
        'order_discount_share': lineTotals.orderDiscountShare,
        'created_at': at,
      },
    ));
    for (final m in line.modifiers) {
      rows.add((
        table: 'order_line_modifiers',
        values: {
          'id': newId(),
          ...scope,
          'order_line_id': lineId,
          'modifier_id': m.id,
          'name': m.name,
          'price': m.price,
          'created_at': at,
        },
      ));
    }
  }
  // Order Rp0 (semua produk gratis) tidak punya pembayaran; server mewajibkan amount > 0.
  if (t.grandTotal > 0) {
    final tendered = order.tendered;
    rows.add((
      table: 'payments',
      values: {
        'id': newId(),
        ...scope,
        'order_id': orderId,
        'shift_id': shiftId,
        'method': order.method.dbValue,
        // QRIS statis tidak bisa dipastikan aplikasi: manager mencocokkan dengan mutasi rekening.
        'status': order.method == PaymentMethod.cash ? 'succeeded' : 'needs_verification',
        'amount': t.grandTotal,
        if (order.method == PaymentMethod.cash && tendered != null) ...{
          'tendered': tendered,
          'change_due': calculateCashChange(amountDue: t.grandTotal, amountReceived: tendered).change,
        },
        'created_at': at,
      },
    ));
  }
  return rows;
}
