import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/payment/cash_payment_page.dart';
import 'package:fnb_pos/features/printer/printer_settings.dart';
import 'package:fnb_pos/features/printer/receipt_printer.dart';
import 'package:fnb_pos/features/receipt/receipt.dart';
import 'package:fnb_pos/features/receipt/receipt_page.dart';
import 'package:fnb_pos/features/sales/sales_repository.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_printer_transport.dart';
import 'printer_test_data.dart';

class _OneReceiptSales extends InMemorySalesRepository {
  _OneReceiptSales(this.data);

  final ReceiptData data;

  @override
  Future<ReceiptData?> receipt(String receiptNo) async => receiptNo == data.receiptNo ? data : null;
}

const _saved = PrinterSettings(address: '57:4C:54:02:C5:D5', name: 'BlueTooth Printer');

Future<void> _pump(WidgetTester tester, Widget home, ReceiptPrinter? printer) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: home,
    builder: printer == null ? null : (context, child) => ReceiptPrinterScope(printer: printer, child: child!),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('riwayat: Cetak salinan mengirim struk bertanda SALINAN; tombol jadi Cetak ulang', (tester) async {
    final transport = FakePrinterTransport();
    final printer = ReceiptPrinter(store: InMemoryPrinterSettingsStore(_saved), transport: transport);
    final receipt = receiptForTest();
    await _pump(tester, ReceiptPage(sales: _OneReceiptSales(receipt), receiptNo: receipt.receiptNo, copy: true), printer);

    expect(find.text('Cetak salinan'), findsOneWidget);
    await tester.tap(find.byKey(const Key('print-receipt')));
    await tester.pumpAndSettle();
    expect(transport.lastText, contains('*** SALINAN ***'));
    expect(find.text('Struk tercetak.'), findsOneWidget);
    expect(find.text('Cetak ulang'), findsOneWidget);
  });

  testWidgets('tanpa printer (mode demo) tombol cetak tidak tampil', (tester) async {
    final receipt = receiptForTest();
    await _pump(tester, ReceiptPage(sales: _OneReceiptSales(receipt), receiptNo: receipt.receiptNo), null);
    expect(find.byKey(const Key('print-receipt')), findsNothing);
    expect(find.text('Pratinjau kertas 58 mm. Printer belum disambungkan.'), findsOneWidget);
  });

  testWidgets('gagal cetak: pesan jelas dan bisa dicoba lagi', (tester) async {
    final transport = FakePrinterTransport(connectOk: false);
    final printer = ReceiptPrinter(store: InMemoryPrinterSettingsStore(_saved), transport: transport);
    final receipt = receiptForTest();
    await _pump(tester, ReceiptPage(sales: _OneReceiptSales(receipt), receiptNo: receipt.receiptNo), printer);

    await tester.tap(find.byKey(const Key('print-receipt')));
    await tester.pumpAndSettle();
    expect(find.text(PrintOutcome.connectFailed.message), findsOneWidget);
    expect(find.text('Coba cetak lagi'), findsOneWidget);

    transport.connectOk = true;
    await tester.tap(find.byKey(const Key('print-receipt')));
    await tester.pumpAndSettle();
    expect(transport.writes, hasLength(1));
  });

  for (final auto in [true, false]) {
    testWidgets('pembayaran berhasil: cetak otomatis ${auto ? 'menyala' : 'mati'}', (tester) async {
      final printed = <String>[];
      await _pump(
        tester,
        CashPaymentPage(
          amountDue: 10400,
          onSelesai: () {},
          save: (_) async => 'TEST01-20261229-0001',
          printReceipt: (no) async {
            printed.add(no);
            return PrintOutcome.printed;
          },
          autoPrint: () async => auto,
        ),
        null,
      );
      await tester.tap(find.byKey(const Key('confirm-payment-button')));
      await tester.pumpAndSettle();

      expect(find.text('Pembayaran Berhasil'), findsOneWidget);
      expect(printed, auto ? ['TEST01-20261229-0001'] : isEmpty);
      expect(find.text(auto ? 'Cetak ulang' : 'Cetak struk'), findsOneWidget);

      await tester.tap(find.byKey(const Key('print-receipt')));
      await tester.pumpAndSettle();
      expect(printed, hasLength(auto ? 2 : 1));
    });
  }
}
