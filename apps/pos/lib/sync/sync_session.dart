import 'package:fnb_core/fnb_core.dart';

import '../features/open_bill/open_bill.dart';
import '../features/order/menu_repository.dart';
import '../features/pin_login/pin_login_repository.dart';
import '../features/receipt/receipt.dart';
import '../features/sales/sales_repository.dart';
import 'relistenable.dart';
import 'sync_state.dart';

/// Hasil membuka sinkron untuk perangkat terdaftar: menu, staf + PIN, dan status sinkron — semuanya lokal.
class SyncSession {
  const SyncSession({
    required this.menu,
    required this.status,
    required this.cashiers,
    required this.pins,
    required this.sales,
    this.pricing = const Stream.empty(),
    this.hasPendingUploads = _nothingPending,
    this.wipe = _nothingToWipe,
  });

  static Future<bool> _nothingPending() async => false;
  static Future<void> _nothingToWipe() async {}

  final MenuRepository menu;

  /// Didengarkan lagi setiap kasir masuk, jadi harus boleh didengarkan berkali-kali ([relistenable]).
  final Stream<SyncSnapshot> status;
  final CashierDirectory cashiers;
  final PinVerifier pins;
  final SalesRepository sales;

  /// Pajak, service, dan pembulatan Cabang; berubah saat owner mengubahnya di server.
  /// Seperti [status], harus boleh didengarkan berkali-kali.
  final Stream<OutletPricing> pricing;

  /// Ada Shift/Order yang belum sampai server.
  final Future<bool> Function() hasPendingUploads;

  /// Menghentikan sinkron dan menghapus semua data di perangkat, termasuk transaksi dan salinan struk.
  final Future<void> Function() wipe;
}

/// Menu yang sumbernya baru siap nanti (database lokal sedang dibuka).
class LazyMenuRepository implements MenuRepository {
  LazyMenuRepository(this._inner);

  final Future<MenuRepository> _inner;

  @override
  Future<Menu> menuForThisOutlet() async => (await _inner).menuForThisOutlet();

  @override
  Stream<Menu> watchMenu() => watchWhenReady(_inner, (r) => r.watchMenu());
}

/// Daftar staf yang sumbernya baru siap nanti.
class LazyCashierDirectory implements CashierDirectory {
  LazyCashierDirectory(this._inner);

  final Future<CashierDirectory> _inner;

  @override
  Stream<List<Cashier>> watchCashiers() => watchWhenReady(_inner, (d) => d.watchCashiers());
}

/// Verifikasi PIN yang sumbernya baru siap nanti.
class LazyPinVerifier implements PinVerifier {
  LazyPinVerifier(this._inner);

  final Future<PinVerifier> _inner;

  @override
  Future<bool> verify(String userId, String pin) async => (await _inner).verify(userId, pin);
}

/// Shift + Order yang sumbernya baru siap nanti.
class LazySalesRepository implements SalesRepository {
  LazySalesRepository(this._inner);

  final Future<SalesRepository> _inner;

  @override
  Stream<OpenShift?> watchOpenShift() => watchWhenReady(_inner, (r) => r.watchOpenShift());

  @override
  Future<void> openShift({required String cashierId, required int openingCash}) async =>
      (await _inner).openShift(cashierId: cashierId, openingCash: openingCash);

  @override
  Future<String> savePaidOrder(PaidOrder order) async => (await _inner).savePaidOrder(order);

  @override
  Future<ReceiptData?> receipt(String receiptNo) async => (await _inner).receipt(receiptNo);

  @override
  Future<ShiftSummary> currentShiftSummary() async => (await _inner).currentShiftSummary();

  @override
  Future<ShiftCash> closeShift({required int countedCash, String note = ''}) async =>
      (await _inner).closeShift(countedCash: countedCash, note: note);

  @override
  Stream<List<SoldOrder>> watchOrders() => watchWhenReady(_inner, (r) => r.watchOrders());

  @override
  Future<void> voidOrder({required String orderId, required String reason, required String approvedBy}) async =>
      (await _inner).voidOrder(orderId: orderId, reason: reason, approvedBy: approvedBy);

  @override
  Stream<List<DiningTable>> watchDiningTables() =>
      watchWhenReady(_inner, (r) => r.watchDiningTables());

  @override
  Stream<List<OpenBill>> watchOpenBills() => watchWhenReady(_inner, (r) => r.watchOpenBills());

  @override
  Future<String> saveOpenBill(OpenBillDraft draft) async => (await _inner).saveOpenBill(draft);

  @override
  Future<void> cancelOpenBill(String id) async => (await _inner).cancelOpenBill(id);
}
