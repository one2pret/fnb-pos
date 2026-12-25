/// Kategori menu yang tampil di rel kiri layar order.
class MenuCategory {
  const MenuCategory({required this.id, required this.name});

  final String id;
  final String name;
}

/// Satu pilihan modifier (mis. "Level 5", "Extra Keju"). Harga dalam rupiah, per unit.
class ModifierOption {
  const ModifierOption({required this.id, required this.name, required this.price});

  final String id;
  final String name;
  final int price;
}

/// Varian Produk (mis. "Regular", "Large"). Harganya MENGGANTIKAN harga dasar Produk;
/// sudah memakai harga Cabang untuk varian ini bila ada.
class MenuVariant {
  const MenuVariant({required this.id, required this.name, required this.price});

  final String id;
  final String name;
  final int price;
}

/// Kelompok pilihan modifier pada Produk (mis. "Level pedas").
/// [minSelect] ≥ 1 berarti wajib dipilih; [maxSelect] == 1 berarti pilih satu (radio).
class ModifierGroup {
  const ModifierGroup({
    required this.id,
    required this.name,
    required this.options,
    this.minSelect = 0,
    this.maxSelect = 1,
  });

  final String id;
  final String name;
  final List<ModifierOption> options;
  final int minSelect;
  final int maxSelect;

  bool get isRequired => minSelect > 0;
  bool get isSingleChoice => maxSelect == 1;

  /// Apakah [selectedIds] (hanya id opsi milik grup ini) memenuhi aturan grup.
  bool isSatisfiedBy(Set<String> selectedIds) {
    final own = options.map((o) => o.id).toSet();
    if (!own.containsAll(selectedIds)) return false;
    return selectedIds.length >= minSelect && selectedIds.length <= maxSelect;
  }
}

/// Produk yang bisa dipesan di Cabang ini, dengan harga Cabang (rupiah).
class MenuItem {
  const MenuItem({
    required this.id,
    required this.categoryId,
    required this.name,
    required this.price,
    this.soldOut = false,
    this.modifierGroups = const [],
    this.variants = const [],
  });

  final String id;
  final String categoryId;
  final String name;
  final int price;

  /// Ditandai habis oleh kasir/manager; tidak bisa ditambahkan ke order.
  final bool soldOut;
  final List<ModifierGroup> modifierGroups;

  /// Bila tidak kosong, setiap Baris Order wajib memakai tepat satu varian (GLOSSARY: Varian).
  final List<MenuVariant> variants;

  bool get hasModifiers => modifierGroups.isNotEmpty;
  bool get hasVariants => variants.isNotEmpty;

  /// Kasir harus memilih sesuatu (varian dan/atau modifier) sebelum Produk masuk keranjang.
  bool get needsChoice => hasVariants || hasModifiers;

  /// Harga terendah yang bisa dibayar (untuk label "dari Rp…" di grid).
  int get lowestPrice =>
      hasVariants ? variants.map((v) => v.price).reduce((a, b) => a < b ? a : b) : price;

  /// Apakah [variant] sah untuk Produk ini: wajib satu dari daftar bila ada varian, null bila tidak ada.
  bool acceptsVariant(MenuVariant? variant) =>
      hasVariants ? variant != null && variants.any((v) => v.id == variant.id) : variant == null;

  /// Apakah kumpulan id opsi [selectedIds] sah untuk Produk ini: setiap id milik
  /// salah satu grup dan setiap grup terpenuhi aturan min/maks-nya.
  bool acceptsSelection(Set<String> selectedIds) {
    final known = {for (final g in modifierGroups) for (final o in g.options) o.id};
    if (!known.containsAll(selectedIds)) return false;
    return modifierGroups.every((g) {
      final own = g.options.map((o) => o.id).toSet();
      return g.isSatisfiedBy(selectedIds.intersection(own));
    });
  }
}

class Menu {
  const Menu({required this.categories, required this.items});

  final List<MenuCategory> categories;
  final List<MenuItem> items;
}

/// Sumber menu. Implementasi nyata membaca SQLite lokal hasil sinkron PowerSync (lib/sync/).
abstract interface class MenuRepository {
  Future<Menu> menuForThisOutlet();

  /// Menu terkini, lalu versi baru setiap kali data tersinkron berubah (mis. harga diubah owner).
  Stream<Menu> watchMenu();
}

/// Menu contoh untuk pengembangan dan tes. Bukan untuk produksi.
class InMemoryMenuRepository implements MenuRepository {
  const InMemoryMenuRepository(this.menu);

  final Menu menu;

  @override
  Future<Menu> menuForThisOutlet() async => menu;

  @override
  Stream<Menu> watchMenu() => Stream.value(menu);
}
