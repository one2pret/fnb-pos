import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../receipt/receipt_layout.dart';
import 'escpos.dart';

/// Tinggi satu baris dalam titik printer: 24 titik = 3 mm, sama dengan jarak baris font A.
const receiptBitmapRowDots = 24;
const _marginDots = 8;

/// Menggambar baris struk ke gambar selebar kertas 58 mm memakai font berlebar tetap yang dibawa
/// aplikasi (RobotoMono: lebar huruf 0,6 em, jadi 20 px × 0,6 = 12 titik → 32 kolom pas 384 titik).
Future<MonoBitmap> renderReceiptBitmap(List<ReceiptLine> lines, {int width = printableDots58mm}) async {
  final height = lines.length * receiptBitmapRowDots + 2 * _marginDots;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
  const style = TextStyle(
    fontFamily: 'RobotoMono',
    fontSize: 20,
    height: 1.2,
    color: Color(0xFF000000),
  );
  for (final (i, l) in lines.indexed) {
    final painter = TextPainter(
      text: TextSpan(text: l.text, style: l.bold ? style.copyWith(fontWeight: FontWeight.w700) : style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: width.toDouble());
    painter.paint(canvas, Offset(0, (_marginDots + i * receiptBitmapRowDots).toDouble()));
    painter.dispose();
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw StateError('Gambar struk tidak bisa dibaca');
    return MonoBitmap.fromRgba(data.buffer.asUint8List(), width: width, height: height);
  } finally {
    image.dispose();
  }
}
