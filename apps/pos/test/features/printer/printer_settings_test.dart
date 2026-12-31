import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/printer/printer_settings.dart';
import 'package:fnb_pos/features/printer/printer_settings_cubit.dart';
import 'package:fnb_pos/features/printer/printer_settings_page.dart';
import 'package:fnb_pos/features/printer/receipt_printer.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_printer_transport.dart';

void main() {
  group('PrinterSettingsCubit', () {
    test('browser: tidak bisa Bluetooth', () async {
      final cubit = PrinterSettingsCubit(
        printer: ReceiptPrinter(store: InMemoryPrinterSettingsStore(), transport: FakePrinterTransport(supported: false)),
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.status, PrinterSettingsStatus.unsupported);
    });

    test('izin ditolak dan Bluetooth mati punya status sendiri; Coba lagi memuat ulang', () async {
      final transport = FakePrinterTransport(permission: false);
      final cubit = PrinterSettingsCubit(
        printer: ReceiptPrinter(store: InMemoryPrinterSettingsStore(), transport: transport),
      );
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.status, PrinterSettingsStatus.permissionDenied);
      transport
        ..permission = true
        ..bluetoothOn = false;
      await cubit.load();
      expect(cubit.state.status, PrinterSettingsStatus.bluetoothOff);
      transport.bluetoothOn = true;
      await cubit.load();
      expect(cubit.state.status, PrinterSettingsStatus.ready);
      expect(cubit.state.paired.single.address, '57:4C:54:02:C5:D5');
    });

    test('memilih printer menyimpan mode teks dan cetak otomatis; mode dan otomatis bisa diubah', () async {
      final store = InMemoryPrinterSettingsStore();
      final cubit = PrinterSettingsCubit(printer: ReceiptPrinter(store: store, transport: FakePrinterTransport()));
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.select(cubit.state.paired.single);
      expect(store.saved, const PrinterSettings(address: '57:4C:54:02:C5:D5', name: 'BlueTooth Printer'));
      await cubit.setMode(PrintMode.image);
      await cubit.setAutoPrint(false);
      expect(store.saved?.mode, PrintMode.image);
      expect(store.saved?.autoPrint, isFalse);
      await cubit.forget();
      expect(store.saved, isNull);
      expect(cubit.state.selected, isNull);
    });

    test('cetak tes mengirim halaman uji ke printer terpilih', () async {
      final transport = FakePrinterTransport();
      final cubit = PrinterSettingsCubit(
        printer: ReceiptPrinter(store: InMemoryPrinterSettingsStore(), transport: transport),
      );
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.select(cubit.state.paired.single);
      await cubit.testPrint();
      expect(cubit.state.testOutcome, PrintOutcome.printed);
      expect(transport.lastText, contains('TES PRINTER'));
      expect(transport.lastText, contains('12345678901234567890123456789012'));
    });
  });

  testWidgets('layar Printer struk: pilih printer, ganti mode, cetak tes', (tester) async {
    final transport = FakePrinterTransport(paired: [
      (name: 'BlueTooth Printer', address: '57:4C:54:02:C5:D5'),
      (name: 'Headset', address: '11:22:33:44:55:66'),
    ]);
    final store = InMemoryPrinterSettingsStore();
    final printer = ReceiptPrinter(store: store, transport: transport);
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider(
        create: (_) => PrinterSettingsCubit(printer: printer)..load(),
        child: const PrinterSettingsPage(),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('BlueTooth Printer'), findsOneWidget);
    expect(find.byKey(const Key('printer-test')), findsNothing);

    await tester.tap(find.byKey(const Key('printer-57:4C:54:02:C5:D5')));
    await tester.pumpAndSettle();
    expect(store.saved?.address, '57:4C:54:02:C5:D5');

    await tester.ensureVisible(find.byKey(const Key('printer-test')));
    await tester.tap(find.byKey(const Key('printer-test')));
    await tester.pumpAndSettle();
    expect(find.text(PrintOutcome.printed.message), findsOneWidget);
    expect(transport.writes, hasLength(1));

    await tester.ensureVisible(find.text('Gambar'));
    await tester.tap(find.text('Gambar'));
    await tester.pumpAndSettle();
    expect(store.saved?.mode, PrintMode.image);
  });

  testWidgets('browser: penjelasan, bukan daftar printer', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: BlocProvider(
        create: (_) => PrinterSettingsCubit(
          printer: ReceiptPrinter(store: InMemoryPrinterSettingsStore(), transport: FakePrinterTransport(supported: false)),
        )..load(),
        child: const PrinterSettingsPage(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('printer-unsupported')), findsOneWidget);
  });
}
