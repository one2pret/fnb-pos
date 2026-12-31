import 'package:fnb_pos/features/printer/printer_transport.dart';

/// Printer tiruan: mencatat byte yang dikirim, bisa disetel gagal di tiap langkah.
class FakePrinterTransport implements PrinterTransport {
  FakePrinterTransport({
    this.supported = true,
    this.permission = true,
    this.bluetoothOn = true,
    this.connectOk = true,
    this.writeOk = true,
    this.paired = const [(name: 'BlueTooth Printer', address: '57:4C:54:02:C5:D5')],
  });

  @override
  final bool supported;
  bool permission;
  bool bluetoothOn;
  bool connectOk;
  bool writeOk;
  List<PairedPrinter> paired;

  String? connectedTo;
  int connects = 0;
  int disconnects = 0;
  final List<List<int>> writes = [];

  @override
  Future<bool> requestPermission() async => permission;

  @override
  Future<bool> isBluetoothOn() async => bluetoothOn;

  @override
  Future<List<PairedPrinter>> pairedPrinters() async => paired;

  @override
  Future<bool> isConnected() async => connectedTo != null;

  @override
  Future<bool> connect(String address) async {
    connects++;
    if (!connectOk) return false;
    connectedTo = address;
    return true;
  }

  @override
  Future<bool> write(List<int> bytes) async {
    // Memberi kesempatan cetakan lain menyela bila antrean tidak bekerja.
    await Future<void>.delayed(Duration.zero);
    if (!writeOk || connectedTo == null) {
      connectedTo = null;
      return false;
    }
    writes.add(List.of(bytes));
    return true;
  }

  @override
  Future<void> disconnect() async {
    disconnects++;
    connectedTo = null;
  }

  /// Teks yang terbaca dari kiriman terakhir (byte ASCII yang tampil).
  String get lastText => String.fromCharCodes(writes.last.where((b) => b >= 0x20 && b <= 0x7E || b == 0x0A));
}
