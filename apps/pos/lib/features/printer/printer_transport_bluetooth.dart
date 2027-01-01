import 'dart:io';

import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

import 'printer_transport.dart';

PrinterTransport createPlatformPrinterTransport() =>
    Platform.isAndroid ? const BluetoothPrinterTransport() : const UnsupportedPrinterTransport();

/// Bluetooth Classic (SPP) lewat paket print_bluetooth_thermal. Printer harus sudah dipasangkan
/// di pengaturan Bluetooth HP; aplikasi tidak memindai perangkat baru.
class BluetoothPrinterTransport implements PrinterTransport {
  const BluetoothPrinterTransport();

  @override
  bool get supported => true;

  @override
  Future<bool> requestPermission() => PrintBluetoothThermal.isPermissionBluetoothGranted;

  @override
  Future<bool> isBluetoothOn() => PrintBluetoothThermal.bluetoothEnabled;

  @override
  Future<List<PairedPrinter>> pairedPrinters() async => [
        for (final p in await PrintBluetoothThermal.pairedBluetooths) (name: p.name, address: p.macAdress),
      ];

  @override
  Future<bool> isConnected() => PrintBluetoothThermal.connectionStatus;

  @override
  Future<bool> connect(String address) => PrintBluetoothThermal.connect(macPrinterAddress: address);

  @override
  Future<bool> write(List<int> bytes) => PrintBluetoothThermal.writeBytes(bytes);

  @override
  Future<void> disconnect() => PrintBluetoothThermal.disconnect;
}
