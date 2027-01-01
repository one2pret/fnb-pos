/// Printer Bluetooth yang sudah dipasangkan (paired) di pengaturan Bluetooth HP.
typedef PairedPrinter = ({String name, String address});

/// Jalur kirim byte ke printer. Di Android: Bluetooth Classic (SPP). Di web dan tes: tiruan.
abstract interface class PrinterTransport {
  /// false = platform ini tidak bisa Bluetooth (mis. preview web).
  bool get supported;

  /// Meminta izin "Perangkat di sekitar" (Android 12+) bila belum; true = diizinkan.
  Future<bool> requestPermission();
  Future<bool> isBluetoothOn();
  Future<List<PairedPrinter>> pairedPrinters();

  /// Masih tersambung ke printer yang terakhir di-[connect]?
  Future<bool> isConnected();
  Future<bool> connect(String address);

  /// Kirim semua byte dalam satu panggilan (jangan dipecah: plugin menambah baris baru di depan tiap kiriman).
  Future<bool> write(List<int> bytes);
  Future<void> disconnect();
}

/// Untuk platform tanpa Bluetooth (preview web).
class UnsupportedPrinterTransport implements PrinterTransport {
  const UnsupportedPrinterTransport();

  @override
  bool get supported => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<bool> isBluetoothOn() async => false;

  @override
  Future<List<PairedPrinter>> pairedPrinters() async => const [];

  @override
  Future<bool> isConnected() async => false;

  @override
  Future<bool> connect(String address) async => false;

  @override
  Future<bool> write(List<int> bytes) async => false;

  @override
  Future<void> disconnect() async {}
}
