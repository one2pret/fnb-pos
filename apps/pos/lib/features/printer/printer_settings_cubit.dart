import 'package:flutter_bloc/flutter_bloc.dart';

import '../receipt/receipt_layout.dart';
import 'printer_settings.dart';
import 'printer_transport.dart';
import 'receipt_printer.dart';

enum PrinterSettingsStatus {
  loading,

  /// Platform tanpa Bluetooth (preview web).
  unsupported,
  permissionDenied,
  bluetoothOff,
  ready,
}

class PrinterSettingsState {
  const PrinterSettingsState({
    this.status = PrinterSettingsStatus.loading,
    this.paired = const [],
    this.selected,
    this.testing = false,
    this.testOutcome,
  });

  final PrinterSettingsStatus status;
  final List<PairedPrinter> paired;
  final PrinterSettings? selected;
  final bool testing;
  final PrintOutcome? testOutcome;

  PrinterSettingsState copyWith({
    PrinterSettingsStatus? status,
    List<PairedPrinter>? paired,
    PrinterSettings? selected,
    bool clearSelected = false,
    bool? testing,
    PrintOutcome? testOutcome,
    bool clearOutcome = false,
  }) =>
      PrinterSettingsState(
        status: status ?? this.status,
        paired: paired ?? this.paired,
        selected: clearSelected ? null : selected ?? this.selected,
        testing: testing ?? this.testing,
        testOutcome: clearOutcome ? null : testOutcome ?? this.testOutcome,
      );
}

/// Layar "Printer struk": pilih printer yang sudah dipasangkan di HP, mode cetak, cetak otomatis, cetak tes.
class PrinterSettingsCubit extends Cubit<PrinterSettingsState> {
  PrinterSettingsCubit({required this.printer}) : super(const PrinterSettingsState());

  final ReceiptPrinter printer;

  PrinterTransport get _transport => printer.transport;

  Future<void> load() async {
    final saved = await printer.settings();
    if (!_transport.supported) {
      emit(state.copyWith(status: PrinterSettingsStatus.unsupported, selected: saved));
      return;
    }
    emit(state.copyWith(status: PrinterSettingsStatus.loading, selected: saved));
    try {
      if (!await _transport.requestPermission()) {
        emit(state.copyWith(status: PrinterSettingsStatus.permissionDenied));
        return;
      }
      if (!await _transport.isBluetoothOn()) {
        emit(state.copyWith(status: PrinterSettingsStatus.bluetoothOff));
        return;
      }
      final paired = await _transport.pairedPrinters();
      emit(state.copyWith(status: PrinterSettingsStatus.ready, paired: paired));
    } catch (_) {
      emit(state.copyWith(status: PrinterSettingsStatus.permissionDenied));
    }
  }

  Future<void> select(PairedPrinter p) async {
    final current = state.selected;
    if (current?.address == p.address) return;
    final next = PrinterSettings(
      address: p.address,
      name: p.name,
      mode: current?.mode ?? PrintMode.text,
      autoPrint: current?.autoPrint ?? true,
    );
    await printer.forgetConnection();
    await _save(next);
  }

  Future<void> setMode(PrintMode mode) async {
    if (state.selected case final s?) await _save(s.copyWith(mode: mode));
  }

  Future<void> setAutoPrint(bool on) async {
    if (state.selected case final s?) await _save(s.copyWith(autoPrint: on));
  }

  Future<void> forget() async {
    await printer.store.clear();
    await printer.forgetConnection();
    emit(state.copyWith(clearSelected: true, clearOutcome: true));
  }

  Future<void> testPrint() async {
    final s = state.selected;
    if (s == null || state.testing) return;
    emit(state.copyWith(testing: true, clearOutcome: true));
    final outcome = await printer.printLines(testPageLines(s), using: s);
    emit(state.copyWith(testing: false, testOutcome: outcome));
  }

  Future<void> _save(PrinterSettings s) async {
    await printer.store.save(s);
    emit(state.copyWith(selected: s, clearOutcome: true));
  }
}

/// Halaman uji: penggaris 32 kolom supaya kelihatan bila printer memotong atau menggeser baris.
List<ReceiptLine> testPageLines(PrinterSettings s) {
  const columns = receiptColumns58mm;
  final out = <ReceiptLine>[];
  void center(String text, {bool bold = false}) {
    for (final l in wrapText(text, columns)) {
      out.add((text: (' ' * ((columns - l.length) ~/ 2) + l).trimRight(), bold: bold));
    }
  }

  center('TES PRINTER', bold: true);
  center('POS FnB');
  out.add((text: '-' * columns, bold: false));
  for (final l in wrapText('Printer: ${s.name}', columns)) {
    out.add((text: l, bold: false));
  }
  out.add((text: 'Mode   : ${s.mode.label}', bold: false));
  out.add((text: '1234567890' * 3 + '12', bold: false));
  out.add((text: 'Tebal: TOTAL Rp59.500', bold: true));
  out.add((text: '-' * columns, bold: false));
  center('Bila baris angka di atas utuh');
  center('dalam satu baris, ukuran pas.');
  return out;
}
