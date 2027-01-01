import 'dart:async';

import 'package:fnb_core/fnb_core.dart';

import '../open_bill/open_bill.dart';
import '../order/cart_cubit.dart';
import '../receipt/receipt.dart';

/// Shift yang sedang berjalan di Perangkat ini.
class OpenShift {
  const OpenShift({required this.id, required this.cashierId, required this.openingCash, required this.openedAt});

  final String id;
  final String cashierId;
  final int openingCash;
  final DateTime openedAt;
}

/// Cara bayar yang didukung layar kasir; [dbValue] = kolom `payments.method`.
enum PaymentMethod {
  cash('cash', 'Tunai'),
  qrisStatic('qris_static', 'QRIS');

  const PaymentMethod(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PaymentMethod fromDb(Object? value) =>
      PaymentMethod.values.firstWhere((m) => m.dbValue == value, orElse: () => PaymentMethod.cash);
}

/// Order lunas di riwayat Shift.
class SoldOrder {
  const SoldOrder({
    required this.id,
    required this.receiptNo,
    required this.grandTotal,
    required this.method,
    required this.at,
    this.items = '',
    this.voidReason,
  });

  final String id;
  final String receiptNo;
  final int grandTotal;
  final PaymentMethod method;
  final DateTime at;

  /// Ringkasan isi, mis. "2× Nasi Goreng, 1× Es Teh".
  final String items;
  final String? voidReason;

  bool get isVoided => voidReason != null;
}

/// Order yang dibayar penuh dengan satu cara bayar, siap disimpan. Semua angka hasil packages/core (ADR-0003).
class PaidOrder {
  const PaidOrder({
    required this.lines,
    required this.orderType,
    required this.pricing,
    required this.totals,
    this.method = PaymentMethod.cash,
    this.tendered,
    this.cashierName = '',
    this.discount,
    this.target,
    this.openBillId,
  }) : assert(method != PaymentMethod.cash || tendered != null, 'tunai wajib berisi uang diterima');

  final List<CartLine> lines;
  final OrderType orderType;
  final OutletPricing pricing;
  final OrderTotals totals;

  final PaymentMethod method;

  /// Uang yang diterima dari pelanggan; null untuk QRIS.
  final int? tendered;

  /// Dicetak di struk.
  final String cashierName;

  /// Diskon Order beserta persetujuannya; besarnya sudah ada di [totals].
  final ApprovedDiscount? discount;

  /// Meja (kolom `orders.dining_table_id`) atau nama bill (`orders.note`); dicetak di struk.
  final BillTarget? target;

  /// Bill terbuka yang dilunasi; dihapus dari perangkat dalam transaksi yang sama dengan penyimpanan Order.
  final String? openBillId;

  String get itemsSummary => [for (final l in lines) '${l.qty}× ${l.name}'].join(', ');
}

/// Ringkasan Shift terbuka untuk layar tutup Shift.
class ShiftSummary {
  const ShiftSummary({
    required this.openingCash,
    required this.cashSales,
    required this.orderCount,
    this.qrisSales = 0,
    this.voidCount = 0,
    this.openBillLabels = const [],
  });

  final int openingCash;

  /// Jumlah pembayaran tunai setelah kembalian, tanpa Order yang di-void.
  final int cashSales;

  /// QRIS tidak masuk laci, jadi tidak ikut Selisih Kas.
  final int qrisSales;

  /// Order lunas, tanpa yang di-void.
  final int orderCount;
  final int voidCount;

  /// Bill yang belum dibayar; Shift baru bisa ditutup setelah semuanya dibayar atau dibatalkan.
  final List<String> openBillLabels;
}

/// Order sudah di-void, tidak dikenal, atau Shift-nya sudah ditutup.
class OrderNotVoidableException implements Exception {
  const OrderNotVoidableException();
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
  Future<String> savePaidOrder(PaidOrder order);

  /// Isi struk yang disimpan saat Order dibayar. null bila tidak ada di perangkat ini.
  Future<ReceiptData?> receipt(String receiptNo);

  /// Order di Shift terbuka, terbaru dulu, termasuk yang di-void.
  Stream<List<SoldOrder>> watchOrders();

  /// Void Order di Shift terbuka. Pemanggil sudah memeriksa PIN manager [approvedBy].
  /// Melempar [OrderNotVoidableException].
  Future<void> voidOrder({required String orderId, required String reason, required String approvedBy});

  /// Melempar [NoOpenShiftException] bila tidak ada Shift terbuka.
  Future<ShiftSummary> currentShiftSummary();

  /// Menutup Shift terbuka dengan hitungan kas kasir dan mengembalikan Selisih Kas.
  /// Melempar [ShiftHasOpenBillsException] bila masih ada bill terbuka.
  Future<ShiftCash> closeShift({required int countedCash, String note = ''});

  /// Meja Cabang ini yang belum dihapus, urut area lalu urutan/nama. Kosong bila owner belum menambah meja
  /// atau belum tersinkron.
  Stream<List<DiningTable>> watchDiningTables();

  /// Bill terbuka di Shift terbuka perangkat ini, yang paling lama dulu.
  Stream<List<OpenBill>> watchOpenBills();

  /// Menyimpan bill baru atau perubahan bill dan mengembalikan id-nya.
  /// Melempar [NoOpenShiftException], [TableTakenException] (meja dipakai bill lain), atau
  /// [OpenBillNotFoundException] (bill sudah dibayar/dibatalkan).
  Future<String> saveOpenBill(OpenBillDraft draft);

  /// Membatalkan bill yang belum dibayar. Belum ada apa pun di server, jadi tidak ada yang perlu di-void.
  Future<void> cancelOpenBill(String id);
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
  final List<PaidOrder> orders = [];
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
  Future<String> savePaidOrder(PaidOrder order) async {
    if (_shift == null) throw const NoOpenShiftException();
    if (failSaves) throw Exception('penyimpanan penuh');
    if (order.openBillId case final id?) {
      if (!_bills.containsKey(id)) throw const OpenBillNotFoundException();
      _bills.remove(id);
      _billChanges.add(_billList());
    }
    orders.add(order);
    final receiptNo = formatReceiptNo(deviceCode: 'TEST01', date: DateTime(2026, 12, 22), sequence: orders.length);
    _receipts[receiptNo] = ReceiptData.fromOrder(
      order,
      outletName: 'Warung Uji',
      receiptNo: receiptNo,
      at: DateTime(2026, 12, 22, 10),
    );
    _sold.insert(
      0,
      SoldOrder(
        id: 'order-${orders.length}',
        receiptNo: receiptNo,
        grandTotal: order.totals.grandTotal,
        method: order.method,
        at: DateTime(2026, 12, 22, 10),
        items: order.itemsSummary,
      ),
    );
    _soldChanges.add(List.of(_sold));
    return receiptNo;
  }

  final Map<String, ReceiptData> _receipts = {};

  @override
  Future<ReceiptData?> receipt(String receiptNo) async => _receipts[receiptNo];

  final List<SoldOrder> _sold = [];
  final _soldChanges = StreamController<List<SoldOrder>>.broadcast();

  /// Manager yang menyetujui void terakhir, untuk diperiksa tes.
  String? voidApprovedBy;

  int _sum(PaymentMethod m) =>
      _sold.where((o) => !o.isVoided && o.method == m).fold(0, (sum, o) => sum + o.grandTotal);

  @override
  Stream<List<SoldOrder>> watchOrders() async* {
    yield List.of(_sold);
    yield* _soldChanges.stream;
  }

  @override
  Future<void> voidOrder({required String orderId, required String reason, required String approvedBy}) async {
    final i = _sold.indexWhere((o) => o.id == orderId && !o.isVoided);
    if (i < 0 || _shift == null) throw const OrderNotVoidableException();
    final o = _sold[i];
    _sold[i] = SoldOrder(
      id: o.id,
      receiptNo: o.receiptNo,
      grandTotal: o.grandTotal,
      method: o.method,
      at: o.at,
      items: o.items,
      voidReason: reason,
    );
    voidApprovedBy = approvedBy;
    _soldChanges.add(List.of(_sold));
  }

  @override
  Future<ShiftSummary> currentShiftSummary() async {
    final shift = _shift;
    if (shift == null) throw const NoOpenShiftException();
    return ShiftSummary(
      openingCash: shift.openingCash,
      cashSales: _sum(PaymentMethod.cash),
      qrisSales: _sum(PaymentMethod.qrisStatic),
      orderCount: _sold.where((o) => !o.isVoided).length,
      voidCount: _sold.where((o) => o.isVoided).length,
      openBillLabels: [for (final b in _billList()) b.label],
    );
  }

  /// Catatan penutupan terakhir, untuk diperiksa tes.
  String? closeNote;

  @override
  Future<ShiftCash> closeShift({required int countedCash, String note = ''}) async {
    final s = await currentShiftSummary();
    if (s.openBillLabels.isNotEmpty) throw ShiftHasOpenBillsException(s.openBillLabels);
    closeNote = note;
    _shift = null;
    _sold.clear();
    _changes.add(null);
    return calculateShiftCash(openingCash: s.openingCash, cashSales: s.cashSales, countedCash: countedCash);
  }

  /// Meja contoh; tes mengisinya langsung.
  List<DiningTable> tables = const [];

  @override
  Stream<List<DiningTable>> watchDiningTables() => Stream.value(tables);

  final Map<String, OpenBill> _bills = {};
  final _billChanges = StreamController<List<OpenBill>>.broadcast();
  var _billSeq = 0;

  List<OpenBill> _billList() => _bills.values.toList()..sort((a, b) => a.openedAt.compareTo(b.openedAt));

  @override
  Stream<List<OpenBill>> watchOpenBills() async* {
    yield _billList();
    yield* _billChanges.stream;
  }

  @override
  Future<String> saveOpenBill(OpenBillDraft draft) async {
    if (_shift == null) throw const NoOpenShiftException();
    if (failSaves) throw Exception('penyimpanan penuh');
    final existing = draft.id == null ? null : _bills[draft.id];
    if (draft.id != null && existing == null) throw const OpenBillNotFoundException();
    if (draft.diningTableId case final table?) {
      for (final b in _bills.values) {
        if (b.diningTableId == table && b.id != draft.id) throw TableTakenException(b.label);
      }
    }
    final id = draft.id ?? 'bill-${++_billSeq}';
    _bills[id] = OpenBill(
      id: id,
      label: draft.label,
      diningTableId: draft.diningTableId,
      orderType: draft.orderType,
      lines: List.unmodifiable(draft.lines),
      discount: draft.discount,
      grandTotal: draft.grandTotal,
      // Urutan dibuka tetap walau bill diubah.
      openedAt: existing?.openedAt ?? DateTime(2026, 12, 22, 10).add(Duration(minutes: _billSeq)),
    );
    _billChanges.add(_billList());
    return id;
  }

  @override
  Future<void> cancelOpenBill(String id) async {
    if (_bills.remove(id) == null) throw const OpenBillNotFoundException();
    _billChanges.add(_billList());
  }
}
