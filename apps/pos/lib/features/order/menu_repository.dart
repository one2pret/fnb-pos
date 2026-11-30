/// Kategori menu yang tampil di rel kiri layar order.
class MenuCategory {
  const MenuCategory({required this.id, required this.name});

  final String id;
  final String name;
}

/// Produk yang bisa dipesan di Cabang ini, dengan harga Cabang (rupiah).
class MenuItem {
  const MenuItem({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.price,
    this.soldOut = false,
  });

  final String id;
  final String categoryId;
  final String name;
  final int price;

  /// Ditandai habis oleh kasir/manager; tidak bisa ditambahkan ke order.
  final bool soldOut;
}

class Menu {
  const Menu({required this.categories, required this.items});

  final List<MenuCategory> categories;
  final List<MenuItem> items;
}

/// Sumber menu. Implementasi nyata membaca SQLite lokal (PowerSync) — tiket #7.
abstract interface class MenuRepository {
  Future<Menu> menuForThisOutlet();
}

/// Menu contoh untuk pengembangan dan tes. Bukan untuk produksi.
class InMemoryMenuRepository implements MenuRepository {
  const InMemoryMenuRepository(this.menu);

  final Menu menu;

  @override
  Future<Menu> menuForThisOutlet() async => menu;
}
