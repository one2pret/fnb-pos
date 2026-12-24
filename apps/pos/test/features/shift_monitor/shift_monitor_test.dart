import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/shift_monitor/shift_monitor_page.dart';
import 'package:fnb_pos/features/shift_monitor/shift_monitor_repository.dart';
import 'package:material_ui/material_ui.dart';

ShiftOverview _row(Map<String, dynamic> override) => ShiftOverview.fromRow({
      'shift_id': 's-1',
      'status': 'open',
      'cashier_name': 'Bambang',
      'device_name': 'Kasir 1',
      'opened_at': '2026-12-24T03:00:00+00:00',
      'closed_at': null,
      'opening_cash': 200000,
      'cash_sales': 69300,
      'qris_sales': 0,
      'qris_pending_count': 0,
      'qris_pending_amount': 0,
      'order_count': 2,
      'void_count': 0,
      'expected_cash': null,
      'counted_cash': null,
      'cash_difference': null,
      'close_note': null,
      ...override,
    });

void main() {
  test('kas seharusnya dan tanda perlu diperiksa', () {
    expect(_row({}).expectedCash, 269300);
    expect(_row({}).hasMismatch, isFalse, reason: 'shift terbuka belum punya catatan tutup');
    expect(_row({'status': 'closed', 'expected_cash': 269300}).hasMismatch, isFalse);
    // Kasus nyata UAT 24 Des: tablet mencatat 200.000 padahal ada penjualan 69.300.
    expect(_row({'status': 'closed', 'expected_cash': 200000}).hasMismatch, isTrue);
  });

  testWidgets('di HP: shift terbuka dan tertutup terpisah; QRIS bisa dicek sampai habis', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = InMemoryShiftMonitorRepository(
      shifts: [
        _row({'qris_sales': 22000, 'qris_pending_count': 1, 'qris_pending_amount': 22000}),
        _row({
          'shift_id': 's-2',
          'status': 'closed',
          'cashier_name': 'Wawan',
          'closed_at': '2026-12-24T11:00:00+00:00',
          'expected_cash': 200000,
          'counted_cash': 199000,
          'cash_difference': -1000,
          'close_note': 'receh kurang',
        }),
      ],
      pending: [PendingQris(paymentId: 'p-1', receiptNo: 'R-1', amount: 22000, at: DateTime(2026, 12, 24, 10))],
    );
    await tester.pumpWidget(MaterialApp(
      home: ShiftMonitorPage(outletId: 'o-1', outletName: 'Warung A - Pusat', repository: repo),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Masih terbuka (1)'), findsOneWidget);
    expect(find.text('Bambang · Kasir 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pending-qris-s-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-qris-p-1')));
    await tester.pumpAndSettle();
    expect(repo.confirmed, ['p-1']);
    expect(find.text('Semua QRIS sudah dicek.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.byKey(const Key('mismatch-s-2')), 200);
    expect(find.text('Sudah ditutup (1)'), findsOneWidget);
    expect(find.text('Kurang ${formatRupiah(1000, symbol: true)}'), findsOneWidget);
  });
}
