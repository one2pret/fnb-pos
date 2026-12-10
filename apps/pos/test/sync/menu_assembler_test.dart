import 'package:fnb_pos/sync/menu_assembler.dart';
import 'package:flutter_test/flutter_test.dart';

MenuRows rows({
  List<Map<String, Object?>> categories = const [],
  List<Map<String, Object?>> products = const [],
  List<Map<String, Object?>> outletPrices = const [],
  List<Map<String, Object?>> modifierGroups = const [],
  List<Map<String, Object?>> modifiers = const [],
  List<Map<String, Object?>> productModifierGroups = const [],
}) =>
    MenuRows(
      categories: categories,
      products: products,
      outletPrices: outletPrices,
      modifierGroups: modifierGroups,
      modifiers: modifiers,
      productModifierGroups: productModifierGroups,
    );

void main() {
  final kategori = [
    {'id': 'c-minum', 'name': 'Minuman', 'sort_order': 2, 'deleted_at': null},
    {'id': 'c-makan', 'name': 'Makanan', 'sort_order': 1, 'deleted_at': null},
    {'id': 'c-hapus', 'name': 'Dihapus', 'sort_order': 0, 'deleted_at': '2026-12-01'},
  ];

  test('harga Cabang menggantikan harga dasar; tanpa harga Cabang pakai harga dasar', () {
    final menu = assembleMenu(rows(
      categories: kategori,
      products: [
        {'id': 'p-nasgor', 'category_id': 'c-makan', 'name': 'Nasi Goreng', 'base_price': 25000, 'is_active': 1},
        {'id': 'p-teh', 'category_id': 'c-minum', 'name': 'Es Teh', 'base_price': 5000, 'is_active': 1},
      ],
      outletPrices: [
        {'product_id': 'p-nasgor', 'variant_id': null, 'price': 27000},
        {'product_id': 'p-teh', 'variant_id': 'v-besar', 'price': 8000},
      ],
    ));
    final harga = {for (final i in menu.items) i.name: i.price};
    expect(harga, {'Es Teh': 5000, 'Nasi Goreng': 27000});
  });

  test('produk dihapus/nonaktif tidak tampil; kategori kosong & dihapus tidak tampil; urutan kategori', () {
    final menu = assembleMenu(rows(
      categories: kategori,
      products: [
        {'id': 'p1', 'category_id': 'c-makan', 'name': 'Mie', 'base_price': 1, 'is_active': 1},
        {'id': 'p2', 'category_id': 'c-makan', 'name': 'Lama', 'base_price': 1, 'is_active': 1, 'deleted_at': 'x'},
        {'id': 'p3', 'category_id': 'c-minum', 'name': 'Nonaktif', 'base_price': 1, 'is_active': 0},
      ],
    ));
    expect(menu.items.map((i) => i.name), ['Mie']);
    expect(menu.categories.map((c) => c.name), ['Makanan']);
  });

  test('produk tanpa kategori (atau kategorinya dihapus) masuk "Lainnya" di akhir', () {
    final menu = assembleMenu(rows(
      categories: kategori,
      products: [
        {'id': 'p1', 'category_id': null, 'name': 'Kerupuk', 'base_price': 2000, 'is_active': 1},
        {'id': 'p2', 'category_id': 'c-hapus', 'name': 'Sisa', 'base_price': 2000, 'is_active': 1},
        {'id': 'p3', 'category_id': 'c-makan', 'name': 'Mie', 'base_price': 2000, 'is_active': 1},
      ],
    ));
    expect(menu.categories.map((c) => c.name), ['Makanan', 'Lainnya']);
    expect(menu.items.where((i) => i.categoryId == uncategorizedId).map((i) => i.name), ['Kerupuk', 'Sisa']);
  });

  test('grup modifier terpasang sesuai urutan; opsi dihapus disembunyikan; aturan min/maks ikut', () {
    final menu = assembleMenu(rows(
      categories: kategori,
      products: [
        {'id': 'p-geprek', 'category_id': 'c-makan', 'name': 'Ayam Geprek', 'base_price': 22000, 'is_active': 1},
      ],
      modifierGroups: [
        {'id': 'g-level', 'name': 'Level pedas', 'min_select': 1, 'max_select': 1},
        {'id': 'g-tambah', 'name': 'Tambahan', 'min_select': 0, 'max_select': 2},
        {'id': 'g-kosong', 'name': 'Kosong', 'min_select': 0, 'max_select': 1},
      ],
      modifiers: [
        {'id': 'm-keju', 'modifier_group_id': 'g-tambah', 'name': 'Keju', 'price': 5000, 'sort_order': 2},
        {'id': 'm-telur', 'modifier_group_id': 'g-tambah', 'name': 'Telur', 'price': 4000, 'sort_order': 1},
        {'id': 'm-lama', 'modifier_group_id': 'g-tambah', 'name': 'Lama', 'price': 1, 'sort_order': 0, 'deleted_at': 'x'},
        {'id': 'm-sedang', 'modifier_group_id': 'g-level', 'name': 'Sedang', 'price': 0, 'sort_order': 1},
      ],
      productModifierGroups: [
        {'product_id': 'p-geprek', 'modifier_group_id': 'g-tambah', 'sort_order': 2},
        {'product_id': 'p-geprek', 'modifier_group_id': 'g-level', 'sort_order': 1},
        {'product_id': 'p-geprek', 'modifier_group_id': 'g-kosong', 'sort_order': 3},
      ],
    ));
    final geprek = menu.items.single;
    expect(geprek.modifierGroups.map((g) => g.name), ['Level pedas', 'Tambahan']);
    expect(geprek.modifierGroups.first.isRequired, isTrue);
    expect(geprek.modifierGroups.last.options.map((o) => '${o.name}:${o.price}'), ['Telur:4000', 'Keju:5000']);
    expect(geprek.modifierGroups.last.maxSelect, 2);
  });

  test('data kosong (belum pernah sinkron) → menu kosong, tidak error', () {
    final menu = assembleMenu(rows());
    expect(menu.items, isEmpty);
    expect(menu.categories, isEmpty);
  });
}
