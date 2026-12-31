import 'package:fnb_core/fnb_core.dart';

import '../order/cart_cubit.dart';
import '../sales/sales_repository.dart';
import 'receipt.dart';

/// Kertas 58 mm memuat 32 karakter per baris (font A printer thermal).
const receiptColumns58mm = 32;

/// Satu baris struk, panjangnya tidak pernah lebih dari jumlah kolom kertas.
typedef ReceiptLine = ({String text, bool bold});

/// Menyusun struk menjadi baris teks. Dipakai pratinjau di layar dan nanti printer,
/// supaya yang dilihat kasir sama dengan yang tercetak.
List<ReceiptLine> layoutReceipt(
  ReceiptData r, {
  int columns = receiptColumns58mm,
  bool copy = false,
  String? voidReason,
}) {
  final out = <ReceiptLine>[];
  void line(String text, {bool bold = false}) => out.add((text: text.trimRight(), bold: bold));
  void center(String text, {bool bold = false}) {
    for (final l in wrapText(text, columns)) {
      line(' ' * ((columns - l.length) ~/ 2) + l, bold: bold);
    }
  }

  void row(String left, String right, {bool bold = false}) {
    // Nilai di kanan tidak pernah terpotong; teks kiri yang turun baris bila tidak muat.
    final parts = wrapText(left, columns - right.length - 1);
    for (final p in parts.take(parts.length - 1)) {
      line(p, bold: bold);
    }
    line(parts.last.padRight(columns - right.length) + right, bold: bold);
  }

  void rule() => line('-' * columns);

  center(r.outletName, bold: true);
  if (voidReason != null) {
    center('*** VOID / BATAL ***', bold: true);
    center('Alasan: $voidReason');
  }
  if (copy) center('*** SALINAN ***', bold: true);
  rule();
  line('No   : ${r.receiptNo}');
  line('Tgl  : ${_dateTime(r.at)}');
  if (r.cashierName.isNotEmpty) {
    for (final l in wrapText('Kasir: ${r.cashierName}', columns)) {
      line(l);
    }
  }
  final type = switch (r.orderType) { OrderType.dineIn => 'Dine-in', OrderType.takeaway => 'Takeaway' };
  for (final l in wrapText('Tipe : $type${r.tableLabel == null ? '' : ' - ${r.tableLabel}'}', columns)) {
    line(l);
  }
  rule();
  for (final i in r.items) {
    for (final l in wrapText(i.name, columns)) {
      line(l);
    }
    for (final m in i.modifiers) {
      final price = m.price == 0 ? '' : ' (+${formatRupiah(m.price)})';
      for (final l in wrapText('+ ${m.name}$price', columns - 2)) {
        line('  $l');
      }
    }
    row('  ${i.qty} x ${formatRupiah(i.unitPrice)}', formatRupiah(i.gross));
  }
  rule();
  row('Subtotal', formatRupiah(r.subtotal));
  if (r.discount != 0) row(r.discountLabel ?? 'Diskon', formatRupiah(-r.discount));
  if (r.serviceCharge != 0) row('Service', formatRupiah(r.serviceCharge));
  if (r.tax != 0) row('${r.pricesIncludeTax ? 'Termasuk PB1' : 'PB1'} ${formatBps(r.taxBps)}', formatRupiah(r.tax));
  if (r.rounding != 0) row('Pembulatan', formatRupiah(r.rounding));
  row('TOTAL', formatRupiah(r.grandTotal, symbol: true), bold: true);
  rule();
  if (r.method == PaymentMethod.cash) {
    row('Tunai', formatRupiah(r.tendered ?? r.grandTotal));
    row('Kembalian', formatRupiah(r.change ?? 0));
  } else {
    row(r.method.label, formatRupiah(r.grandTotal));
  }
  line('');
  center('Terima kasih');
  return out;
}

/// 1000 → "10%", 1050 → "10,5%".
String formatBps(int bps) {
  final fraction = (bps % 100).toString().padLeft(2, '0').replaceFirst(RegExp(r'0+$'), '');
  return '${bps ~/ 100}${fraction.isEmpty ? '' : ',$fraction'}%';
}

String _dateTime(DateTime at) {
  final t = at.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}

/// Memecah teks di spasi supaya tiap baris maksimal [width]; kata yang terlalu panjang dipotong.
/// Karakter di luar ASCII diganti karena printer thermal murah mencetaknya sebagai simbol acak.
List<String> wrapText(String text, int width) {
  final clean = text
      .replaceAll(RegExp('[·•–—]'), '-')
      .replaceAll(RegExp('[‘’]'), "'")
      .replaceAll(RegExp('[“”]'), '"')
      .replaceAll('×', 'x')
      .replaceAll(RegExp(r'\s'), ' ')
      .replaceAll(RegExp(r'[^\x20-\x7E]'), '?');
  final indent = clean.substring(0, clean.length - clean.trimLeft().length);
  final lines = <String>[];
  var current = indent;
  var hasWord = false;
  for (var word in clean.trim().split(RegExp(' +'))) {
    if (hasWord && current.length + 1 + word.length <= width) {
      current += ' $word';
      continue;
    }
    if (hasWord) {
      lines.add(current);
      current = '';
    }
    while (current.length + word.length > width) {
      final room = width - current.length;
      lines.add(current + word.substring(0, room));
      word = word.substring(room);
      current = '';
    }
    current += word;
    hasWord = true;
  }
  lines.add(current);
  return lines;
}
