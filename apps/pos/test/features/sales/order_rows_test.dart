import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/order/cart_cubit.dart';
import 'package:fnb_pos/features/order/menu_repository.dart';
import 'package:fnb_pos/features/sales/order_rows.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';

void main() {
  test('nomor struk dan kode perangkat', () {
    expect(deviceReceiptCode('a1b2c3d4-0000-4000-8000-000000000000'), 'A1B2C3');
    expect(formatReceiptNo(deviceCode: 'A1B2C3', date: DateTime(2026, 1, 5), sequence: 7), 'A1B2C3-20260105-0007');
  });

  test('order dengan modifier → baris sesuai urutan dan aturan server', () {
    const pricing = OutletPricing(taxBps: 1000);
    const geprek = MenuItem(
      id: 'p-geprek',
      categoryId: 'c',
      name: 'Ayam Geprek',
      price: 22000,
      modifierGroups: [
        ModifierGroup(id: 'g', name: 'Tambahan', minSelect: 0, maxSelect: 1, options: [
          ModifierOption(id: 'm-telur', name: 'Telur', price: 4000),
        ]),
      ],
    );
    final cart = CartCubit(pricing: pricing);
    addTearDown(cart.close);
    cart
      ..add(geprek, modifiers: const [ModifierOption(id: 'm-telur', name: 'Telur', price: 4000)])
      ..increment(cart.state.lines.single.key);

    var n = 0;
    final rows = rowsForPaidCashOrder(
      order: PaidCashOrder(
        lines: cart.state.lines,
        orderType: OrderType.takeaway,
        pricing: pricing,
        totals: cart.state.totals,
        tendered: 60000,
      ),
      orderId: 'o1',
      receiptNo: 'R1',
      tenantId: 't',
      outletId: 'cab',
      deviceId: 'd',
      shiftId: 's',
      now: DateTime.utc(2026, 12, 22, 3),
      newId: () => 'id${++n}',
    );

    expect(rows.map((r) => r.table), ['orders', 'order_lines', 'order_line_modifiers', 'payments']);
    expect(rows.every((r) => r.values['tenant_id'] == 't' && r.values['outlet_id'] == 'cab'), isTrue);
    final order = rows[0].values;
    expect(order['status'], 'open', reason: 'server mewajibkan order dimulai open');
    expect(order['order_type'], 'takeaway');
    expect(order['grand_total'], 57200); // (22.000 + 4.000) × 2 + PB1 10%
    final line = rows[1].values;
    expect([line['unit_price'], line['qty'], line['gross']], [22000, 2, 52000]);
    expect(rows[2].values['order_line_id'], line['id']);
    final pay = rows[3].values;
    expect([pay['amount'], pay['tendered'], pay['change_due']], [57200, 60000, 2800]);
  });
}
