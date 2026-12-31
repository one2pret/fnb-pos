import 'package:fnb_core/fnb_core.dart';

import '../order/cart_cubit.dart';
import '../order/menu_repository.dart';

/// Meja di Cabang ini (tabel `dining_tables`), tersinkron dari server. Diatur owner/manager di "Meja".
class DiningTable {
  const DiningTable({required this.id, required this.name, this.areaName, this.seats = 4, this.sortOrder = 0});

  final String id;
  final String name;

  /// Nama area (mis. "Indoor", "Teras"); null = tanpa area.
  final String? areaName;
  final int seats;
  final int sortOrder;
}

/// Urut area (tanpa area paling akhir), lalu urutan, lalu nama dengan angka alami ("Meja 2" sebelum "Meja 10").
List<DiningTable> sortDiningTables(Iterable<DiningTable> tables) {
  int byArea(DiningTable a, DiningTable b) => switch ((a.areaName, b.areaName)) {
        (null, null) => 0,
        (null, _) => 1,
        (_, null) => -1,
        (final x?, final y?) => x.toLowerCase().compareTo(y.toLowerCase()),
      };
  return tables.toList()
    ..sort((a, b) {
      final area = byArea(a, b);
      if (area != 0) return area;
      final order = a.sortOrder.compareTo(b.sortOrder);
      if (order != 0) return order;
      return compareNatural(a.name, b.name);
    });
}

/// Membandingkan teks dengan angka sebagai angka: "Meja 2" < "Meja 10".
int compareNatural(String a, String b) {
  final pattern = RegExp(r'(\d+)|(\D+)');
  final pa = pattern.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final pb = pattern.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();
  for (var i = 0; i < pa.length && i < pb.length; i++) {
    final na = int.tryParse(pa[i]);
    final nb = int.tryParse(pb[i]);
    final c = (na != null && nb != null) ? na.compareTo(nb) : pa[i].compareTo(pb[i]);
    if (c != 0) return c;
  }
  return pa.length.compareTo(pb.length);
}

/// Bill terbuka: Order dine-in yang disimpan dulu dan dibayar belakangan.
///
/// Disimpan di tabel `open_bills` yang dikirim ke server dan disinkron ke semua tablet Cabang ini, jadi
/// bill tidak hilang walau data aplikasi terhapus, dan tablet lain bisa melanjutkan atau membayarnya.
/// Saat dibayar, bill menjadi Order lunas biasa milik Shift tablet yang membayar (jalur bayar yang sama
/// dengan order biasa), lalu bill ditandai lunas. Bill bukan transaksi uang; uang hanya ada di Order.
class OpenBill {
  const OpenBill({
    required this.id,
    required this.label,
    required this.orderType,
    required this.lines,
    required this.grandTotal,
    required this.openedAt,
    this.diningTableId,
    this.discount,
  });

  final String id;

  /// Nama meja ("Meja 5") atau nama bebas ("Pak Budi") yang tampil di daftar bill.
  final String label;

  /// Meja di denah; null = bill bernama tanpa meja.
  final String? diningTableId;
  final OrderType orderType;

  /// Harga disalin saat item dipesan, jadi bill tidak berubah walau harga menu diubah sesudahnya.
  final List<CartLine> lines;
  final ApprovedDiscount? discount;

  /// Grand Total saat bill terakhir disimpan (hasil OrderCalculator), hanya untuk ditampilkan di daftar.
  final int grandTotal;
  final DateTime openedAt;

  int get itemCount => lines.fold(0, (sum, l) => sum + l.qty);
}

/// Bill baru atau perubahan bill yang akan disimpan.
class OpenBillDraft {
  const OpenBillDraft({
    required this.label,
    required this.orderType,
    required this.lines,
    required this.grandTotal,
    this.id,
    this.diningTableId,
    this.discount,
  });

  /// null = bill baru.
  final String? id;
  final String label;
  final String? diningTableId;
  final OrderType orderType;
  final List<CartLine> lines;
  final ApprovedDiscount? discount;
  final int grandTotal;
}

/// Meja itu sudah punya bill terbuka lain.
class TableTakenException implements Exception {
  const TableTakenException(this.label);

  /// Nama bill yang sudah memakai meja itu.
  final String label;
}

/// Shift tidak bisa ditutup selama masih ada bill terbuka.
class ShiftHasOpenBillsException implements Exception {
  const ShiftHasOpenBillsException(this.labels);

  final List<String> labels;
}

/// Bill sudah dibayar atau dibatalkan di layar lain.
class OpenBillNotFoundException implements Exception {
  const OpenBillNotFoundException();
}

/// Pesan untuk layar; null = valid.
String? validateBillName(String name) {
  final t = name.trim();
  if (t.isEmpty) return 'Isi nama, mis. nama pelanggan.';
  if (t.length > 40) return 'Nama maksimal 40 huruf.';
  return null;
}

// ---------------------------------------------------------------------------
// Isi bill sebagai JSON (kolom `open_bills.content`, jsonb di server). Dibaca semua tablet Cabang ini.
// ---------------------------------------------------------------------------

Map<String, Object?> openBillContentToJson({required List<CartLine> lines, ApprovedDiscount? discount}) => {
      'v': 1,
      'lines': [for (final l in lines) _lineToJson(l)],
      if (discount != null) 'discount': _discountToJson(discount),
    };

({List<CartLine> lines, ApprovedDiscount? discount}) openBillContentFromJson(Map<String, dynamic> json) {
  final discount = json['discount'] as Map<String, dynamic>?;
  return (
    lines: [for (final l in (json['lines'] as List).cast<Map<String, dynamic>>()) _lineFromJson(l)],
    discount: discount == null ? null : _discountFromJson(discount),
  );
}

Map<String, Object?> _lineToJson(CartLine l) => {
      'product_id': l.item.id,
      'category_id': l.item.categoryId,
      'product_name': l.item.name,
      'base_price': l.item.price,
      'qty': l.qty,
      if (l.variant case final v?) 'variant': {'id': v.id, 'name': v.name, 'price': v.price},
      'modifiers': [
        for (final m in l.modifiers) {'id': m.id, 'name': m.name, 'price': m.price},
      ],
    };

CartLine _lineFromJson(Map<String, dynamic> j) {
  final v = j['variant'] as Map<String, dynamic>?;
  final variant = v == null
      ? null
      : MenuVariant(id: v['id'] as String, name: v['name'] as String, price: (v['price'] as num).toInt());
  return CartLine(
    // Salinan Produk saat dipesan: cukup untuk nama, harga, dan kunci baris di keranjang.
    item: MenuItem(
      id: j['product_id'] as String,
      categoryId: (j['category_id'] as String?) ?? '',
      name: j['product_name'] as String,
      price: (j['base_price'] as num).toInt(),
      variants: variant == null ? const [] : [variant],
    ),
    qty: (j['qty'] as num).toInt(),
    variant: variant,
    modifiers: [
      for (final m in (j['modifiers'] as List? ?? const []).cast<Map<String, dynamic>>())
        ModifierOption(id: m['id'] as String, name: m['name'] as String, price: (m['price'] as num).toInt()),
    ],
  );
}

Map<String, Object?> _discountToJson(ApprovedDiscount d) => {
      'type': d.dbType,
      'value': d.dbValue,
      'reason': d.reason,
      'approved_by': d.approvedBy,
      'approver_name': d.approverName,
    };

ApprovedDiscount _discountFromJson(Map<String, dynamic> j) {
  final value = (j['value'] as num).toInt();
  return ApprovedDiscount(
    discount: j['type'] == 'percent' ? PercentDiscount(value) : AmountDiscount(value),
    reason: j['reason'] as String? ?? '',
    approvedBy: j['approved_by'] as String,
    approverName: j['approver_name'] as String? ?? '',
  );
}
