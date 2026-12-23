import 'dart:async';

import 'package:fnb_core/fnb_core.dart';

import '../order/cart_cubit.dart';

/// Shift yang sedang berjalan di Perangkat ini.
class OpenShift {
  const OpenShift({required this.id, required this.cashierId, required this.openingCash, required this.openedAt});

  final String id;
  final String cashierId;
  final int openingCash;
  final DateTime openedAt;
}

/// Order yang dibayar tunai penuh, siap disimpan. Semua angka hasil packages/core (ADR-0003).
class PaidCashOrder {
  const PaidCashOrder({
    required this.lines,
    required this.orderType,
    required this.pricing,
    required this.totals,
    required this.tendered,
  });

  final List<CartLine> lines;
  final OrderType orderType;
  final OutletPricing pricing;
  final OrderTotals totals;

  /// Uang yang diterima dari pelanggan.
  final int tendered;
}

/// Ringkasan Shift terbuka untuk layar tutup Shift.
class ShiftSummary {
  const ShiftSummary({required this.openingCash, required this.cashSales, required this.orderCount});

  final int openingCash;

  /// Jumlah pembayaran tunai setelah kembalian.
  final int cashSales;
  final int orderCount;
}

class NoOpenShiftException implements Exception {
  const NoOpenShiftException();
}

/// Shift dan Order di database lokal. Berhasil = sudah tersimpan di perangkat;
/// pengiriman ke server menyusul sendiri (offline-first).
abstract interface class SalesRepository {
  /// Shift terbuka di Perangkat ini, atau null; berubah saat shift dibuka/ditutup.
  Stream<OpenShift?> watchOpenShift();

  Future<void> openShift({required String cashierId, required int openingCash});

  /// Menyimpan Order lunas dan mengembalikan nomor struk.
  /// Melempar [NoOpenShiftException] bila tidak ada Shift terbuka.
  Future<String> savePaidCashOrder(PaidCashOrder order);

  /// Melempar [NoOpenShiftException] bila tidak ada Shift terbuka.
  Future<ShiftSummary> currentShiftSummary();

  /// Menutup Shift terbuka dengan hitungan kas kasir dan mengembalikan Selisih Kas.
  Future<ShiftCash> closeShift({required int countedCash, String note = ''});
}

/// Nomor struk: kode perangkat + tanggal lokal + urutan harian, mis. `A1B2C3-20261222-0001`.
String formatReceiptNo({required String deviceCode, required DateTime date, required int sequence}) {
  String pad(int v, int width) => v.toString().padLeft(width, '0');
  return '$deviceCode-${pad(date.year, 4)}${pad(date.month, 2)}${pad(date.day, 2)}-${pad(sequence, 4)}';
}

/// Kode perangkat untuk nomor struk, dari 6 karakter pertama UUID perangkat.
/// Bisa dipakai offline dan praktis tidak bentrok antar perangkat satu Cabang.
String deviceReceiptCode(String deviceId) => deviceId.replaceAll('-', '').substring(0, 6).toUpperCase();

/// Untuk tes.
class InMemorySalesRepository implements SalesRepository {
  InMemorySalesRepository({OpenShift? shift, this.failSaves = false}) : _shift = shift;

  OpenShift? _shift;
  bool failSaves;
  final List<PaidCashOrder> orders = [];
  final _changes = StreamController<OpenShift?>.broadcast();

  @override
  Stream<OpenShift?> watchOpenShift() async* {
    yield _shift;
    yield* _changes.stream;
  }

  @override
  Future<void> openShift({required String cashierId, required int openingCash}) async {
    _shift = OpenShift(id: 'shift-1', cashierId: cashierId, openingCash: openingCash, openedAt: DateTime.now());
    _changes.add(_shift);
  }

  @override
  Future<String> savePaidCashOrder(PaidCashOrder order) async {
    if (_shift == null) throw const NoOpenShiftException();
    if (failSaves) throw Exception('penyimpanan penuh');
    orders.add(order);
    return formatReceiptNo(deviceCode: 'TEST01', date: DateTime(2026, 12, 22), sequence: orders.length);
  }

  @override
  Future<ShiftSummary> currentShiftSummary() async {
    final shift = _shift;
    if (shift == null) throw const NoOpenShiftException();
    return ShiftSummary(
      openingCash: shift.openingCash,
      cashSales: orders.fold(0, (sum, o) => sum + o.totals.grandTotal),
      orderCount: orders.length,
    );
  }

  /// Catatan penutupan terakhir, untuk diperiksa tes.
  String? closeNote;

  @override
  Future<ShiftCash> closeShift({required int countedCash, String note = ''}) async {
    final s = await currentShiftSummary();
    closeNote = note;
    _shift = null;
    _changes.add(null);
    return calculateShiftCash(openingCash: s.openingCash, cashSales: s.cashSales, countedCash: countedCash);
  }
}
