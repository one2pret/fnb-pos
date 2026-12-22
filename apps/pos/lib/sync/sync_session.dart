import '../features/order/menu_repository.dart';
import '../features/pin_login/pin_login_repository.dart';
import 'sync_state.dart';

/// Hasil membuka sinkron untuk perangkat terdaftar: menu, staf + PIN, dan status sinkron — semuanya lokal.
class SyncSession {
  const SyncSession({required this.menu, required this.status, required this.cashiers, required this.pins});

  final MenuRepository menu;
  final Stream<SyncSnapshot> status;
  final CashierDirectory cashiers;
  final PinVerifier pins;
}

/// Menu yang sumbernya baru siap nanti (database lokal sedang dibuka).
class LazyMenuRepository implements MenuRepository {
  LazyMenuRepository(this._inner);

  final Future<MenuRepository> _inner;

  @override
  Future<Menu> menuForThisOutlet() async => (await _inner).menuForThisOutlet();

  @override
  Stream<Menu> watchMenu() => Stream.fromFuture(_inner).asyncExpand((r) => r.watchMenu());
}

/// Daftar staf yang sumbernya baru siap nanti.
class LazyCashierDirectory implements CashierDirectory {
  LazyCashierDirectory(this._inner);

  final Future<CashierDirectory> _inner;

  @override
  Stream<List<Cashier>> watchCashiers() => Stream.fromFuture(_inner).asyncExpand((d) => d.watchCashiers());
}

/// Verifikasi PIN yang sumbernya baru siap nanti.
class LazyPinVerifier implements PinVerifier {
  LazyPinVerifier(this._inner);

  final Future<PinVerifier> _inner;

  @override
  Future<bool> verify(String userId, String pin) async => (await _inner).verify(userId, pin);
}
