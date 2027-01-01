import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/printer/escpos.dart';
import 'package:fnb_pos/features/printer/receipt_bitmap.dart';

void main() {
  testWidgets('struk digambar selebar 384 titik, 24 titik per baris, ada tinta', (tester) async {
    final bmp = await tester.runAsync(() => renderReceiptBitmap(const [
          (text: 'TES PRINTER', bold: true),
          (text: '12345678901234567890123456789012', bold: false),
          (text: '', bold: false),
        ]));
    expect(bmp, isNotNull);
    expect(bmp!.width, printableDots58mm);
    expect(bmp.height, 3 * receiptBitmapRowDots + 16);
    expect(bmp.bits.any((b) => b != 0), isTrue);
    // Baris kosong di akhir tetap putih.
    final lastRowStart = (bmp.height - 12) * bmp.bytesPerRow;
    expect(bmp.bits.sublist(lastRowStart).every((b) => b == 0), isTrue);
  });
}
