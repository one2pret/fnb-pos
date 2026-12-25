import '../features/order/menu_repository.dart';

/// Baris mentah dari SQLite lokal (hasil sinkron PowerSync), per tabel.
/// Boolean Postgres tiba sebagai integer 0/1; uang sebagai integer rupiah.
class MenuRows {
  const MenuRows({
    required this.categories,
    required this.products,
    required this.outletPrices,
    required this.modifierGroups,
    required this.modifiers,
    required this.productModifierGroups,
    this.variants = const [],
  });

  final List<Map<String, Object?>> categories;
  final List<Map<String, Object?>> products;
  final List<Map<String, Object?>> outletPrices;
  final List<Map<String, Object?>> modifierGroups;
  final List<Map<String, Object?>> modifiers;
  final List<Map<String, Object?>> productModifierGroups;

  /// Tabel `product_variants`.
  final List<Map<String, Object?>> variants;
}

/// Kategori untuk Produk tanpa kategori.
const uncategorizedId = '_lainnya';

/// Menyusun [Menu] untuk satu Cabang dari baris tersinkron.
///
/// Aturan:
/// - Produk/kategori/modifier yang dihapus (`deleted_at` terisi) tidak tampil;
///   Produk nonaktif (`is_active` = 0) tidak tampil.
/// - Harga = harga Cabang (`outlet_prices` tanpa varian) bila ada, selain itu `base_price`.
/// - Varian yang belum dihapus ikut, urut `sort_order` lalu nama; harganya = harga Cabang untuk
///   varian itu (`outlet_prices.variant_id`) bila ada, selain itu `product_variants.price`.
///   Sinkron hanya mengirim `outlet_prices` Cabang perangkat ini, jadi tidak perlu filter Cabang.
/// - Urutan: kategori menurut `sort_order` lalu nama; Produk menurut nama;
///   grup modifier menurut urutan di Produk; opsi menurut `sort_order` lalu nama.
/// - Kategori tanpa Produk tidak ditampilkan.
Menu assembleMenu(MenuRows rows) {
  bool alive(Map<String, Object?> r) => r['deleted_at'] == null;
  bool truthy(Object? v) => v == true || v == 1 || v == '1' || v == 'true';
  int asInt(Object? v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);
  String asText(Object? v) => v == null ? '' : '$v';

  final outletPrice = <String, int>{
    for (final p in rows.outletPrices)
      if (p['variant_id'] == null) asText(p['product_id']): asInt(p['price']),
  };

  final outletVariantPrice = <String, int>{
    for (final p in rows.outletPrices)
      if (p['variant_id'] != null) asText(p['variant_id']): asInt(p['price']),
  };

  final variantRows = <String, List<Map<String, Object?>>>{};
  for (final v in rows.variants.where(alive)) {
    variantRows.putIfAbsent(asText(v['product_id']), () => []).add(v);
  }

  final options = <String, List<Map<String, Object?>>>{};
  for (final m in rows.modifiers.where(alive)) {
    options.putIfAbsent(asText(m['modifier_group_id']), () => []).add(m);
  }
  int bySortThenName(Map<String, Object?> a, Map<String, Object?> b) {
    final s = asInt(a['sort_order']).compareTo(asInt(b['sort_order']));
    return s != 0 ? s : asText(a['name']).compareTo(asText(b['name']));
  }

  final groups = <String, ModifierGroup>{};
  for (final g in rows.modifierGroups.where(alive)) {
    final id = asText(g['id']);
    final opts = [...?options[id]]..sort(bySortThenName);
    if (opts.isEmpty) continue;
    groups[id] = ModifierGroup(
      id: id,
      name: asText(g['name']),
      minSelect: asInt(g['min_select']),
      maxSelect: asInt(g['max_select']) < 1 ? 1 : asInt(g['max_select']),
      options: [
        for (final o in opts)
          ModifierOption(id: asText(o['id']), name: asText(o['name']), price: asInt(o['price'])),
      ],
    );
  }

  final groupsOfProduct = <String, List<Map<String, Object?>>>{};
  for (final link in rows.productModifierGroups) {
    groupsOfProduct.putIfAbsent(asText(link['product_id']), () => []).add(link);
  }

  final liveCategories = {
    for (final c in rows.categories.where(alive)) asText(c['id']): c,
  };

  for (final list in variantRows.values) {
    list.sort(bySortThenName);
  }

  final items = <MenuItem>[];
  for (final p in rows.products.where(alive)) {
    if (p.containsKey('is_active') && !truthy(p['is_active'])) continue;
    final id = asText(p['id']);
    final rawCategory = asText(p['category_id']);
    final links = [...?groupsOfProduct[id]]
      ..sort((a, b) => asInt(a['sort_order']).compareTo(asInt(b['sort_order'])));
    items.add(MenuItem(
      id: id,
      categoryId: liveCategories.containsKey(rawCategory) ? rawCategory : uncategorizedId,
      name: asText(p['name']),
      price: outletPrice[id] ?? asInt(p['base_price']),
      modifierGroups: [
        for (final l in links)
          if (groups[asText(l['modifier_group_id'])] case final g?) g,
      ],
      variants: [
        for (final v in variantRows[id] ?? const <Map<String, Object?>>[])
          MenuVariant(
            id: asText(v['id']),
            name: asText(v['name']),
            price: outletVariantPrice[asText(v['id'])] ?? asInt(v['price']),
          ),
      ],
    ));
  }
  items.sort((a, b) => a.name.compareTo(b.name));

  final usedCategories = items.map((i) => i.categoryId).toSet();
  final sortedCategories = liveCategories.values
      .where((c) => usedCategories.contains(asText(c['id'])))
      .toList()
    ..sort(bySortThenName);
  return Menu(
    categories: [
      for (final c in sortedCategories) MenuCategory(id: asText(c['id']), name: asText(c['name'])),
      if (usedCategories.contains(uncategorizedId))
        const MenuCategory(id: uncategorizedId, name: 'Lainnya'),
    ],
    items: items,
  );
}
