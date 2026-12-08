import '../features/order/menu_repository.dart';
import 'sync_state.dart';

/// Hasil membuka sinkron untuk perangkat terdaftar: sumber menu lokal + status sinkron.
class SyncSession {
  const SyncSession({required this.menu, required this.status});

  final MenuRepository menu;
  final Stream<SyncSnapshot> status;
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
