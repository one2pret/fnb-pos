import 'printer_transport.dart';

/// Web: tidak ada Bluetooth Classic di browser.
PrinterTransport createPlatformPrinterTransport() => const UnsupportedPrinterTransport();
