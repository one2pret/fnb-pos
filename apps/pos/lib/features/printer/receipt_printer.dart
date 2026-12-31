import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../receipt/receipt.dart';
import '../receipt/receipt_layout.dart';
import 'escpos.dart';
import 'printer_settings.dart';
import 'printer_transport.dart';
import 'receipt_bitmap.dart';

enum PrintOutcome {
  printed('Struk tercetak.'),
  unsupported('Cetak Bluetooth hanya bisa dari aplikasi Android (APK), tidak dari browser.'),
  noPrinter('Belum ada printer. Pilih dulu di Menu > Printer struk.'),
  permissionDenied('Izin Bluetooth ditolak. Izinkan "Perangkat di sekitar" untuk aplikasi ini di Pengaturan HP.'),
  bluetoothOff('Bluetooth HP mati. Nyalakan lalu coba lagi.'),
  connectFailed('Printer tidak tersambung. Pastikan printer menyala dan dekat, lalu coba lagi.'),
  writeFailed('Struk gagal terkirim ke printer. Coba lagi.'),
  receiptMissing('Struk order ini tidak tersimpan di perangkat.');

  const PrintOutcome(this.message);

  final String message;
  bool get ok => this == PrintOutcome.printed;
}

/// Mencetak struk ke printer Bluetooth pilihan perangkat ini.
/// Sambungan dibiarkan terbuka setelah mencetak: memutus tepat setelah mengirim bisa memotong ujung
/// struk yang masih di jalan. Cetakan berikutnya memakai sambungan yang sama bila masih hidup.
class ReceiptPrinter {
  ReceiptPrinter({
    required this.store,
    required this.transport,
    Future<MonoBitmap> Function(List<ReceiptLine> lines)? render,
  }) : _render = render ?? renderReceiptBitmap;

  final PrinterSettingsStore store;
  final PrinterTransport transport;
  final Future<MonoBitmap> Function(List<ReceiptLine> lines) _render;

  String? _connectedTo;
  Future<void> _queue = Future.value();

  bool get supported => transport.supported;

  Future<PrinterSettings?> settings() => store.load();

  /// Cetak otomatis setelah bayar? false bila belum ada printer.
  Future<bool> autoPrintEnabled() async => supported && ((await store.load())?.autoPrint ?? false);

  Future<PrintOutcome> printReceipt(ReceiptData receipt, {bool copy = false, String? voidReason}) =>
      printLines(layoutReceipt(receipt, copy: copy, voidReason: voidReason));

  /// Satu cetakan pada satu waktu: dua tekan beruntun tidak boleh mencampur byte dua struk.
  Future<PrintOutcome> printLines(List<ReceiptLine> lines, {PrinterSettings? using}) {
    final result = _queue.then((_) => _print(lines, using));
    _queue = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<PrintOutcome> _print(List<ReceiptLine> lines, PrinterSettings? using) async {
    if (!transport.supported) return PrintOutcome.unsupported;
    final s = using ?? await store.load();
    if (s == null) return PrintOutcome.noPrinter;
    try {
      if (!await transport.requestPermission()) return PrintOutcome.permissionDenied;
      if (!await transport.isBluetoothOn()) return PrintOutcome.bluetoothOff;
      final bytes = switch (s.mode) {
        PrintMode.text => escPosText(lines),
        PrintMode.image => escPosRaster(await _render(lines)),
      };
      if (_connectedTo != s.address || !await transport.isConnected()) {
        _connectedTo = null;
        if (!await transport.connect(s.address)) return PrintOutcome.connectFailed;
        _connectedTo = s.address;
      }
      if (await transport.write(bytes)) return PrintOutcome.printed;
      _connectedTo = null;
      return PrintOutcome.writeFailed;
    } catch (_) {
      _connectedTo = null;
      return PrintOutcome.writeFailed;
    }
  }

  /// Dipanggil saat printer diganti: sambungan lama ditutup.
  Future<void> forgetConnection() async {
    _connectedTo = null;
    try {
      await transport.disconnect();
    } catch (_) {}
  }
}

/// Menyediakan [ReceiptPrinter] untuk layar kasir. Tanpa scope (mode demo dan tes lama)
/// tombol cetak tidak tampil.
class ReceiptPrinterScope extends InheritedWidget {
  const ReceiptPrinterScope({super.key, required this.printer, required super.child});

  final ReceiptPrinter printer;

  static ReceiptPrinter? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReceiptPrinterScope>()?.printer;

  @override
  bool updateShouldNotify(ReceiptPrinterScope oldWidget) => oldWidget.printer != printer;
}

/// Tombol cetak beserta keterangan hasilnya. [autoStart] true → langsung mencetak saat tampil
/// (layar "Pembayaran Berhasil"). Setelah berhasil, tombol menjadi "Cetak ulang".
class PrintReceiptButton extends StatefulWidget {
  const PrintReceiptButton({super.key, required this.onPrint, this.autoStart, this.label = 'Cetak struk'});

  final Future<PrintOutcome> Function() onPrint;
  final Future<bool> Function()? autoStart;
  final String label;

  @override
  State<PrintReceiptButton> createState() => _PrintReceiptButtonState();
}

class _PrintReceiptButtonState extends State<PrintReceiptButton> {
  bool _busy = false;
  PrintOutcome? _last;

  @override
  void initState() {
    super.initState();
    final auto = widget.autoStart;
    if (auto != null) {
      unawaited(auto().then((yes) {
        if (yes && mounted && !_busy && _last == null) _print();
      }, onError: (Object _) {}));
    }
  }

  Future<void> _print() async {
    setState(() => _busy = true);
    PrintOutcome outcome;
    try {
      outcome = await widget.onPrint();
    } catch (_) {
      outcome = PrintOutcome.writeFailed;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _last = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final last = _last;
    final printedBefore = last?.ok ?? false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: OutlinedButton.icon(
            key: const Key('print-receipt'),
            onPressed: _busy ? null : _print,
            icon: _busy
                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.print),
            label: Text(
              _busy ? 'Mencetak…' : (printedBefore ? 'Cetak ulang' : (last == null ? widget.label : 'Coba cetak lagi')),
              style: const TextStyle(fontSize: 18),
            ),
          ),
        ),
        if (last != null && !_busy)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              last.message,
              key: const Key('print-outcome'),
              textAlign: TextAlign.center,
              style: TextStyle(color: last.ok ? theme.colorScheme.primary : theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
