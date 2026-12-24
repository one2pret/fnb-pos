import 'package:fnb_core/fnb_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Satu Shift di layar pantau owner/manager. Angka penjualan tidak termasuk Order yang di-void.
class ShiftOverview {
  const ShiftOverview({
    required this.id,
    required this.isOpen,
    required this.cashierName,
    required this.deviceName,
    required this.openedAt,
    this.closedAt,
    required this.openingCash,
    required this.cashSales,
    required this.qrisSales,
    this.qrisPendingCount = 0,
    this.qrisPendingAmount = 0,
    required this.orderCount,
    this.voidCount = 0,
    this.recordedExpectedCash,
    this.countedCash,
    this.cashDifference,
    this.closeNote,
  });

  factory ShiftOverview.fromRow(Map<String, dynamic> r) {
    String text(String key, String fallback) {
      final v = (r[key] as String?)?.trim() ?? '';
      return v.isEmpty ? fallback : v;
    }

    return ShiftOverview(
      id: r['shift_id'] as String,
      isOpen: r['status'] == 'open',
      cashierName: text('cashier_name', 'Tanpa nama'),
      deviceName: text('device_name', 'Perangkat'),
      openedAt: DateTime.parse(r['opened_at'] as String),
      closedAt: r['closed_at'] == null ? null : DateTime.parse(r['closed_at'] as String),
      openingCash: r['opening_cash'] as int,
      cashSales: r['cash_sales'] as int,
      qrisSales: r['qris_sales'] as int,
      qrisPendingCount: r['qris_pending_count'] as int,
      qrisPendingAmount: r['qris_pending_amount'] as int,
      orderCount: r['order_count'] as int,
      voidCount: r['void_count'] as int,
      recordedExpectedCash: r['expected_cash'] as int?,
      countedCash: r['counted_cash'] as int?,
      cashDifference: r['cash_difference'] as int?,
      closeNote: r['close_note'] as String?,
    );
  }

  final String id;
  final bool isOpen;
  final String cashierName;
  final String deviceName;
  final DateTime openedAt;
  final DateTime? closedAt;
  final int openingCash;
  final int cashSales;
  final int qrisSales;
  final int qrisPendingCount;
  final int qrisPendingAmount;
  final int orderCount;
  final int voidCount;

  /// Kas seharusnya yang dicatat tablet saat menutup Shift; null bila masih terbuka.
  final int? recordedExpectedCash;
  final int? countedCash;
  final int? cashDifference;
  final String? closeNote;

  /// Kas seharusnya menurut transaksi yang sudah diterima server.
  int get expectedCash =>
      calculateShiftCash(openingCash: openingCash, cashSales: cashSales, countedCash: 0).expectedCash;

  /// Catatan tablet berbeda dari transaksi di server: perlu diperiksa.
  bool get hasMismatch => recordedExpectedCash != null && recordedExpectedCash != expectedCash;
}

/// Pembayaran QRIS statis yang dananya belum dicek manager.
class PendingQris {
  const PendingQris({required this.paymentId, required this.receiptNo, required this.amount, required this.at});

  final String paymentId;
  final String receiptNo;
  final int amount;
  final DateTime at;
}

/// Data langsung dari server (butuh internet) memakai sesi owner/manager.
abstract interface class ShiftMonitorRepository {
  Future<List<ShiftOverview>> shiftsOf(String outletId);
  Future<List<PendingQris>> pendingQris(String shiftId);

  /// Manager menyatakan dana sudah masuk ke rekening.
  Future<void> confirmQris(String paymentId);
}

class SupabaseShiftMonitorRepository implements ShiftMonitorRepository {
  SupabaseShiftMonitorRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<ShiftOverview>> shiftsOf(String outletId) async {
    final rows = await _client.rpc<List<dynamic>>('shift_overview', params: {'p_outlet': outletId});
    return [for (final r in rows) ShiftOverview.fromRow(Map<String, dynamic>.from(r as Map))];
  }

  @override
  Future<List<PendingQris>> pendingQris(String shiftId) async {
    final rows = await _client
        .from('payments')
        .select('id, order_id, amount, created_at')
        .eq('shift_id', shiftId)
        .eq('status', 'needs_verification')
        .order('created_at');
    if (rows.isEmpty) return const [];
    final orderIds = [for (final r in rows) r['order_id'] as String];
    final orders = await _client.from('orders').select('id, receipt_no').inFilter('id', orderIds);
    final voids = await _client.from('order_voids').select('order_id').inFilter('order_id', orderIds);
    final receipt = {for (final o in orders) o['id'] as String: o['receipt_no'] as String};
    final voided = {for (final v in voids) v['order_id'] as String};
    return [
      for (final r in rows)
        if (!voided.contains(r['order_id']))
          PendingQris(
            paymentId: r['id'] as String,
            receiptNo: receipt[r['order_id']] ?? '-',
            amount: r['amount'] as int,
            at: DateTime.parse(r['created_at'] as String),
          ),
    ];
  }

  @override
  Future<void> confirmQris(String paymentId) =>
      _client.rpc<void>('verify_static_qris', params: {'p_payment': paymentId});
}

/// Untuk tes.
class InMemoryShiftMonitorRepository implements ShiftMonitorRepository {
  InMemoryShiftMonitorRepository({this.shifts = const [], this.pending = const []});

  List<ShiftOverview> shifts;
  List<PendingQris> pending;
  final List<String> confirmed = [];

  @override
  Future<List<ShiftOverview>> shiftsOf(String outletId) async => shifts;

  @override
  Future<List<PendingQris>> pendingQris(String shiftId) async =>
      [for (final p in pending) if (!confirmed.contains(p.paymentId)) p];

  @override
  Future<void> confirmQris(String paymentId) async => confirmed.add(paymentId);
}
