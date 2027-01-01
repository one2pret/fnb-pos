import 'dart:typed_data';

import '../receipt/receipt_layout.dart';

/// Perintah ESC/POS yang dipahami hampir semua printer thermal 58 mm murah.
/// Hanya perintah dasar: printer tanpa pemotong kertas mengabaikan perintah potong, jadi tidak dipakai.
abstract final class EscPos {
  static const init = [0x1B, 0x40]; // ESC @ : reset, buang sisa buffer
  static const boldOn = [0x1B, 0x45, 0x01]; // ESC E 1
  static const boldOff = [0x1B, 0x45, 0x00]; // ESC E 0
  static const lineFeed = 0x0A;

  /// ESC d n : maju n baris supaya bagian bawah struk melewati pisau sobek.
  static List<int> feed(int lines) => [0x1B, 0x64, lines];
}

/// Lebar area cetak kertas 58 mm (203 dpi): 384 titik = 32 karakter font A (12 titik).
const printableDots58mm = 384;

/// Baris kosong di akhir struk supaya bisa disobek tanpa memotong "Terima kasih".
const _tailFeedLines = 4;

/// Mode teks: huruf dicetak oleh font printer. Cepat dan tajam; hanya ASCII.
List<int> escPosText(List<ReceiptLine> lines) {
  final out = <int>[...EscPos.init];
  for (final l in lines) {
    if (l.bold) out.addAll(EscPos.boldOn);
    out.addAll(_ascii(l.text));
    if (l.bold) out.addAll(EscPos.boldOff);
    out.add(EscPos.lineFeed);
  }
  out.addAll(EscPos.feed(_tailFeedLines));
  return out;
}

/// Karakter di luar ASCII dicetak printer murah sebagai simbol acak; layoutReceipt sudah menggantinya,
/// ini pengaman terakhir untuk teks yang tidak lewat wrapText.
List<int> _ascii(String text) => [for (final c in text.codeUnits) c >= 0x20 && c <= 0x7E ? c : 0x3F];

/// Gambar hitam-putih 1 bit per titik, baris demi baris, bit paling kiri = bit tertinggi (format GS v 0).
class MonoBitmap {
  MonoBitmap({required this.width, required this.height, required this.bits})
      : assert(width % 8 == 0, 'lebar harus kelipatan 8'),
        assert(bits.length == width ~/ 8 * height, 'ukuran data tidak cocok');

  /// Dari piksel RGBA (mis. hasil Image.toByteData): titik gelap jadi hitam.
  factory MonoBitmap.fromRgba(Uint8List rgba, {required int width, required int height, int threshold = 128}) {
    final bytesPerRow = width ~/ 8;
    final bits = Uint8List(bytesPerRow * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        // Transparan dianggap putih (kertas).
        final alpha = rgba[i + 3];
        final luminance = (rgba[i] * 299 + rgba[i + 1] * 587 + rgba[i + 2] * 114) ~/ 1000;
        final shade = 255 - ((255 - luminance) * alpha ~/ 255);
        if (shade < threshold) bits[y * bytesPerRow + (x >> 3)] |= 0x80 >> (x & 7);
      }
    }
    return MonoBitmap(width: width, height: height, bits: bits);
  }

  final int width;
  final int height;
  final Uint8List bits;

  int get bytesPerRow => width ~/ 8;

  bool isBlack(int x, int y) => bits[y * bytesPerRow + (x >> 3)] & (0x80 >> (x & 7)) != 0;
}

/// Mode gambar: struk dikirim sebagai gambar raster (GS v 0). Lebih lambat, tapi tampil sama persis
/// dengan pratinjau dan tetap jalan di printer yang font-nya bermasalah.
/// Dipecah per [bandRows] baris karena printer murah punya buffer kecil untuk satu perintah gambar.
List<int> escPosRaster(MonoBitmap image, {int bandRows = 128}) {
  final out = <int>[...EscPos.init];
  final w = image.bytesPerRow;
  for (var top = 0; top < image.height; top += bandRows) {
    final rows = image.height - top < bandRows ? image.height - top : bandRows;
    out.addAll([0x1D, 0x76, 0x30, 0x00, w & 0xFF, w >> 8, rows & 0xFF, rows >> 8]);
    out.addAll(image.bits.sublist(top * w, (top + rows) * w));
  }
  out.addAll(EscPos.feed(_tailFeedLines));
  return out;
}
