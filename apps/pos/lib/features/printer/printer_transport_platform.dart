// Plugin Bluetooth mengimpor dart:io, jadi hanya dimuat di platform yang punya dart:io.
// Build web (preview) memakai stub dan tetap jalan.
export 'printer_transport_stub.dart' if (dart.library.io) 'printer_transport_bluetooth.dart';
