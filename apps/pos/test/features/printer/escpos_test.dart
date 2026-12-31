import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fnb_pos/features/printer/escpos.dart';

void main() {
  test('mode teks: reset, baris tebal diapit ESC E, baris baru, lalu maju kertas', () {
    final bytes = escPosText(const [
      (text: 'Kopi', bold: true),
      (text: 'Rp9', bold: false),
    ]);
    expect(bytes, [
      0x1B, 0x40, //
      0x1B, 0x45, 0x01, ...'Kopi'.codeUnits, 0x1B, 0x45, 0x00, 0x0A,
      ...'Rp9'.codeUnits, 0x0A,
      0x1B, 0x64, 0x04,
    ]);
  });

  test('mode teks: karakter di luar ASCII dikirim sebagai tanda tanya', () {
    final bytes = escPosText(const [(text: 'Caf\u00e9', bold: false)]);
    expect(bytes.sublist(2, 7), [...'Caf'.codeUnits, 0x3F, 0x0A]);
  });

  test('MonoBitmap dari RGBA: gelap jadi hitam, terang dan transparan jadi putih', () {
    // 8 × 1 piksel: hitam, putih, abu tua, abu muda, transparan hitam, hitam, putih, hitam.
    const px = <List<int>>[
      [0, 0, 0, 255],
      [255, 255, 255, 255],
      [60, 60, 60, 255],
      [200, 200, 200, 255],
      [0, 0, 0, 0],
      [0, 0, 0, 255],
      [255, 255, 255, 255],
      [0, 0, 0, 255],
    ];
    final bmp = MonoBitmap.fromRgba(Uint8List.fromList(px.expand((p) => p).toList()), width: 8, height: 1);
    expect(bmp.bits, [0xA5]); // 1010 0101
    expect(bmp.isBlack(0, 0), isTrue);
    expect(bmp.isBlack(4, 0), isFalse);
  });

  test('mode gambar: GS v 0 dipecah per pita baris, data utuh dan berurutan', () {
    // Lebar 16 titik (2 byte/baris), 5 baris, pita 2 baris → 2 + 2 + 1.
    final bits = Uint8List.fromList(List.generate(10, (i) => i + 1));
    final bytes = escPosRaster(MonoBitmap(width: 16, height: 5, bits: bits), bandRows: 2);
    expect(bytes, [
      0x1B, 0x40,
      0x1D, 0x76, 0x30, 0x00, 2, 0, 2, 0, 1, 2, 3, 4,
      0x1D, 0x76, 0x30, 0x00, 2, 0, 2, 0, 5, 6, 7, 8,
      0x1D, 0x76, 0x30, 0x00, 2, 0, 1, 0, 9, 10,
      0x1B, 0x64, 0x04,
    ]);
  });

  test('lebar 58 mm: 384 titik = 48 byte per baris', () {
    final bmp = MonoBitmap(width: printableDots58mm, height: 300, bits: Uint8List(48 * 300));
    final bytes = escPosRaster(bmp);
    // Pita pertama: 128 baris.
    expect(bytes.sublist(2, 10), [0x1D, 0x76, 0x30, 0x00, 48, 0, 128, 0]);
    // 3 pita (128 + 128 + 44) × (8 byte kepala) + data + reset + maju kertas.
    expect(bytes.length, 2 + 3 * 8 + 48 * 300 + 3);
  });
}
