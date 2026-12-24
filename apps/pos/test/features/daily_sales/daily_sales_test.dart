import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:fnb_pos/features/daily_sales/daily_sales_page.dart';
import 'package:fnb_pos/features/daily_sales/daily_sales_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Bentuk jawaban RPC `daily_sales`.
final _yesterday = DailySales.fromJson({
  'order_count': 2,
  'subtotal': 54000,
  'service_charge': 0,
  'tax': 5400,
  'rounding': 0,
  'grand_total': 59400,
  'cash': 29700,
  'qris': 29700,
  'qris_pending': 29700,
  'void_count': 1,
  'void_total': 11000,
  'products': [
    {'name': 'Nasi Goreng', 'qty': 2, 'amount': 54000},
  ],
});

void main() {
  testWidgets('HP: pindah hari, void terpisah, tidak bisa ke hari esok, gagal muat bisa diulang', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = InMemoryDailySalesRepository({DateTime(2026, 12, 31): _yesterday});
    await tester.pumpWidget(MaterialApp(
      home: DailySalesPage(
        outletId: 'o-1',
        outletName: 'Warung A - Pusat',
        repository: repo,
        clock: () => DateTime(2027, 1, 1, 9),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Hari ini, 1 Jan 2027'), findsOneWidget);
    expect(find.text('Belum ada penjualan di tanggal ini.'), findsOneWidget);
    expect(tester.widget<IconButton>(find.byKey(const Key('next-day'))).onPressed, isNull);

    await tester.tap(find.byKey(const Key('previous-day')));
    await tester.pumpAndSettle();
    expect(find.text('Kamis, 31 Des 2026'), findsOneWidget);
    expect(find.text(formatRupiah(59400, symbol: true)), findsOneWidget);
    expect(find.text('Dari QRIS, belum dicek'), findsOneWidget);
    expect(find.text('Di-void (1 order)'), findsOneWidget);
    expect(find.text('2× Nasi Goreng'), findsOneWidget);
    expect(find.text('Service'), findsNothing);

    repo.fail = true;
    await tester.tap(find.byKey(const Key('next-day')));
    await tester.pumpAndSettle();
    expect(find.textContaining('gagal dimuat'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Hari ini, 1 Jan 2027'), findsOneWidget);
  });
}
