import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/printer/escpos.dart';
import 'package:fnb_pos/features/printer/printer_settings.dart';
import 'package:fnb_pos/features/printer/receipt_printer.dart';
import 'package:fnb_pos/features/receipt/receipt_layout.dart';

import 'fake_printer_transport.dart';
import 'printer_test_data.dart';

const _printer = PrinterSettings(address: '57:4C:54:02:C5:D5', name: 'BlueTooth Printer');

void main() {
  late FakePrinterTransport transport;
  late InMemoryPrinterSettingsStore store;
  late List<List<ReceiptLine>> rendered;
  late ReceiptPrinter printer;

  setUp(() {
    transport = FakePrinterTransport();
    store = InMemoryPrinterSettingsStore(_printer);
    rendered = [];
    printer = ReceiptPrinter(
      store: store,
      transport: transport,
      render: (lines) async {
        rendered.add(lines);
        return MonoBitmap(width: 8, height: 1, bits: Uint8List.fromList([0xFF]));
      },
    );
  });

  test('mode teks: struk yang sama dengan pratinjau, termasuk varian, diskon, service, PB1', () async {
    final outcome = await printer.printReceipt(receiptForTest());
    expect(outcome, PrintOutcome.printed);
    expect(transport.connectedTo, _printer.address);
    expect(transport.writes.single, escPosText(layoutReceipt(receiptForTest())));
    final text = transport.lastText;
    for (final part in ['Es Teh (Jumbo)', 'Diskon 10%', 'Service', 'PB1 10%', 'TOTAL', 'Rp10.400']) {
      expect(text, contains(part));
    }
    expect(rendered, isEmpty);
  });

  test('mode gambar: baris struk digambar lalu dikirim sebagai raster', () async {
    store.saved = _printer.copyWith(mode: PrintMode.image);
    expect(await printer.printReceipt(receiptForTest(), copy: true), PrintOutcome.printed);
    expect(rendered.single, layoutReceipt(receiptForTest(), copy: true));
    expect(transport.writes.single.sublist(2, 10), [0x1D, 0x76, 0x30, 0x00, 1, 0, 1, 0]);
  });

  test('salinan dari riwayat ditandai SALINAN', () async {
    await printer.printReceipt(receiptForTest(), copy: true);
    expect(transport.lastText, contains('*** SALINAN ***'));
  });

  test('sambungan dipakai ulang; tersambung lagi bila putus', () async {
    await printer.printReceipt(receiptForTest());
    await printer.printReceipt(receiptForTest());
    expect(transport.connects, 1);
    transport.connectedTo = null; // printer dimatikan lalu dinyalakan
    await printer.printReceipt(receiptForTest());
    expect(transport.connects, 2);
    expect(transport.writes, hasLength(3));
  });

  test('dua cetakan beruntun tidak saling menyela', () async {
    final a = printer.printLines(const [(text: 'A', bold: false)]);
    final b = printer.printLines(const [(text: 'B', bold: false)]);
    expect(await Future.wait([a, b]), [PrintOutcome.printed, PrintOutcome.printed]);
    expect(transport.writes.map(String.fromCharCodes).map((s) => s.contains('A') ? 'A' : 'B'), ['A', 'B']);
  });

  test('pesan jelas untuk tiap kegagalan', () async {
    expect(
      await ReceiptPrinter(store: store, transport: FakePrinterTransport(supported: false)).printReceipt(receiptForTest()),
      PrintOutcome.unsupported,
    );

    store.saved = null;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.noPrinter);
    store.saved = _printer;

    transport.permission = false;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.permissionDenied);
    transport.permission = true;

    transport.bluetoothOn = false;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.bluetoothOff);
    transport.bluetoothOn = true;

    transport.connectOk = false;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.connectFailed);
    transport.connectOk = true;

    transport.writeOk = false;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.writeFailed);
    expect(transport.writes, isEmpty);

    // Setelah gagal kirim, cetakan berikutnya menyambung ulang dan berhasil.
    transport.writeOk = true;
    expect(await printer.printReceipt(receiptForTest()), PrintOutcome.printed);
  });

  test('cetak otomatis hanya bila printer dipilih dan setelan menyala', () async {
    expect(await printer.autoPrintEnabled(), isTrue);
    store.saved = _printer.copyWith(autoPrint: false);
    expect(await printer.autoPrintEnabled(), isFalse);
    store.saved = null;
    expect(await printer.autoPrintEnabled(), isFalse);
  });

  test('setelan printer tersimpan dan terbaca utuh', () {
    const s = PrinterSettings(address: 'AA:BB', name: 'X', mode: PrintMode.image, autoPrint: false);
    expect(PrinterSettings.decode(s.encode()), s);
    expect(PrinterSettings.decode(null), isNull);
    // Data lama tanpa mode/auto → teks dan otomatis.
    expect(PrinterSettings.decode('{"address":"AA","name":"Y"}'), const PrinterSettings(address: 'AA', name: 'Y'));
  });
}
