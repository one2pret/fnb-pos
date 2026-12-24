import 'package:supabase_flutter/supabase_flutter.dart';

typedef ProductSales = ({String name, int qty, int amount});

/// Penjualan satu Cabang pada satu tanggal; dijumlahkan di database (RPC `daily_sales`).
/// Order yang di-void tidak termasuk, kecuali di [voidCount] dan [voidTotal].
class DailySales {
  const DailySales({
    required this.orderCount,
    required this.subtotal,
    required this.serviceCharge,
    required this.tax,
    required this.rounding,
    required this.grandTotal,
    required this.cash,
    required this.qris,
    required this.qrisPending,
    required this.voidCount,
    required this.voidTotal,
    required this.products,
  });

  factory DailySales.fromJson(Map<String, dynamic> j) => DailySales(
        orderCount: j['order_count'] as int,
        subtotal: j['subtotal'] as int,
        serviceCharge: j['service_charge'] as int,
        tax: j['tax'] as int,
        rounding: j['rounding'] as int,
        grandTotal: j['grand_total'] as int,
        cash: j['cash'] as int,
        qris: j['qris'] as int,
        qrisPending: j['qris_pending'] as int,
        voidCount: j['void_count'] as int,
        voidTotal: j['void_total'] as int,
        products: [
          for (final p in (j['products'] as List).cast<Map<String, dynamic>>())
            (name: p['name'] as String, qty: p['qty'] as int, amount: p['amount'] as int),
        ],
      );

  final int orderCount;

  /// Nilai produk setelah diskon, sebelum service dan pajak.
  final int subtotal;
  final int serviceCharge;
  final int tax;
  final int rounding;
  final int grandTotal;
  final int cash;

  /// Termasuk [qrisPending], yang dananya belum dicek manager.
  final int qris;
  final int qrisPending;
  final int voidCount;
  final int voidTotal;

  /// Terlaris dulu.
  final List<ProductSales> products;
}

/// Data langsung dari server (butuh internet) memakai sesi owner/manager.
abstract interface class DailySalesRepository {
  /// Hanya tanggal dari [day] yang dipakai, menurut zona waktu Cabang.
  Future<DailySales> salesOn(String outletId, DateTime day);
}

class SupabaseDailySalesRepository implements DailySalesRepository {
  SupabaseDailySalesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<DailySales> salesOn(String outletId, DateTime day) async {
    final date = '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    final json = await _client
        .rpc<Map<String, dynamic>>('daily_sales', params: {'p_outlet': outletId, 'p_day': date});
    return DailySales.fromJson(json);
  }
}

/// Untuk tes. Kunci: tanggal tanpa jam.
class InMemoryDailySalesRepository implements DailySalesRepository {
  InMemoryDailySalesRepository([this.byDay = const {}]);

  Map<DateTime, DailySales> byDay;
  bool fail = false;

  static const empty = DailySales(
    orderCount: 0,
    subtotal: 0,
    serviceCharge: 0,
    tax: 0,
    rounding: 0,
    grandTotal: 0,
    cash: 0,
    qris: 0,
    qrisPending: 0,
    voidCount: 0,
    voidTotal: 0,
    products: [],
  );

  @override
  Future<DailySales> salesOn(String outletId, DateTime day) async {
    if (fail) throw Exception('offline');
    return byDay[DateTime(day.year, day.month, day.day)] ?? empty;
  }
}
