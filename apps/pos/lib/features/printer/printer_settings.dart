import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum PrintMode {
  /// Huruf dicetak font printer: cepat, tajam, hanya ASCII.
  text,

  /// Struk dikirim sebagai gambar: sama persis dengan pratinjau, untuk printer yang hurufnya kacau.
  image;

  String get label => switch (this) {
        PrintMode.text => 'Teks',
        PrintMode.image => 'Gambar',
      };
}

/// Printer struk yang dipilih di perangkat ini. Milik perangkat (tablet/HP), bukan Cabang:
/// tiap kasir bisa punya printernya sendiri.
class PrinterSettings {
  const PrinterSettings({
    required this.address,
    required this.name,
    this.mode = PrintMode.text,
    this.autoPrint = true,
  });

  /// Alamat Bluetooth (MAC), mis. 57:4C:54:02:C5:D5.
  final String address;
  final String name;
  final PrintMode mode;

  /// Cetak otomatis setelah pembayaran berhasil.
  final bool autoPrint;

  PrinterSettings copyWith({PrintMode? mode, bool? autoPrint}) =>
      PrinterSettings(address: address, name: name, mode: mode ?? this.mode, autoPrint: autoPrint ?? this.autoPrint);

  String encode() => jsonEncode({'address': address, 'name': name, 'mode': mode.name, 'auto': autoPrint});

  static PrinterSettings? decode(String? raw) {
    if (raw == null) return null;
    final j = jsonDecode(raw) as Map<String, dynamic>;
    return PrinterSettings(
      address: j['address'] as String,
      name: j['name'] as String,
      mode: PrintMode.values.asNameMap()[j['mode']] ?? PrintMode.text,
      autoPrint: j['auto'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PrinterSettings &&
      other.address == address &&
      other.name == name &&
      other.mode == mode &&
      other.autoPrint == autoPrint;

  @override
  int get hashCode => Object.hash(address, name, mode, autoPrint);
}

abstract interface class PrinterSettingsStore {
  Future<PrinterSettings?> load();
  Future<void> save(PrinterSettings settings);
  Future<void> clear();
}

class SecurePrinterSettingsStore implements PrinterSettingsStore {
  SecurePrinterSettingsStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'receipt_printer';
  final FlutterSecureStorage _storage;

  @override
  Future<PrinterSettings?> load() async {
    try {
      return PrinterSettings.decode(await _storage.read(key: _key));
    } catch (_) {
      // Data rusak atau tidak terbaca → anggap belum memilih printer.
      return null;
    }
  }

  @override
  Future<void> save(PrinterSettings settings) => _storage.write(key: _key, value: settings.encode());

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class InMemoryPrinterSettingsStore implements PrinterSettingsStore {
  InMemoryPrinterSettingsStore([this.saved]);

  PrinterSettings? saved;

  @override
  Future<PrinterSettings?> load() async => saved;

  @override
  Future<void> save(PrinterSettings settings) async => saved = settings;

  @override
  Future<void> clear() async => saved = null;
}
