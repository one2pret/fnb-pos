import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/uuid.dart';

/// Kategori menu tingkat tenant (tabel `categories`).
class AdminCategory {
  const AdminCategory({required this.id, required this.name, this.sortOrder = 0});

  final String id;
  final String name;
  final int sortOrder;
}

/// Varian Produk (tabel `product_variants`). Harga varian MENGGANTIKAN harga dasar Produk.
class AdminVariant {
  const AdminVariant({required this.id, required this.productId, required this.name, required this.price, this.sortOrder = 0});

  final String id;
  final String productId;
  final String name;

  /// Rupiah (integer, ADR-0002).
  final int price;
  final int sortOrder;
}

/// Produk tingkat tenant (tabel `products`) beserta varian yang belum dihapus.
class AdminProduct {
  const AdminProduct({
    required this.id,
    required this.name,
    required this.basePrice,
    this.categoryId,
    this.isActive = true,
    this.variants = const [],
  });

  final String id;
  final String name;

  /// Rupiah (integer, ADR-0002).
  final int basePrice;

  /// null = tanpa kategori (tampil di "Lainnya").
  final String? categoryId;

  /// Produk nonaktif tidak tampil di kasir, tapi tetap ada untuk laporan dan bisa diaktifkan lagi.
  final bool isActive;
  final List<AdminVariant> variants;
}

/// Isi menu satu tenant untuk layar kelola menu.
class MenuCatalog {
  const MenuCatalog({required this.categories, required this.products});

  /// Urut `sort_order` lalu nama.
  final List<AdminCategory> categories;

  /// Urut nama.
  final List<AdminProduct> products;

  /// Produk per kategori; Produk tanpa kategori atau yang kategorinya dihapus ada di kunci null.
  Map<String?, List<AdminProduct>> productsByCategory() {
    final known = {for (final c in categories) c.id};
    final grouped = <String?, List<AdminProduct>>{};
    for (final p in products) {
      final key = known.contains(p.categoryId) ? p.categoryId : null;
      grouped.putIfAbsent(key, () => []).add(p);
    }
    return grouped;
  }
}

enum MenuAdminFailureReason { forbidden, network, unknown }

class MenuAdminFailure implements Exception {
  const MenuAdminFailure(this.reason);
  final MenuAdminFailureReason reason;

  @override
  String toString() => 'MenuAdminFailure($reason)';
}

/// Kelola menu oleh owner (butuh internet). Perubahan sampai ke tablet lewat sinkron
/// (stream `tenant_menu` di powersync/sync-config.yaml). Hak tulis dijaga RLS
/// (`app.can_manage_tenant`: owner, atau manager tingkat tenant).
///
/// Semua method melempar [MenuAdminFailure].
abstract interface class MenuAdminRepository {
  Future<MenuCatalog> load(String tenantId);

  /// Membuat (id null) atau mengubah kategori. Mengembalikan id.
  Future<String> saveCategory({required String tenantId, String? id, required String name, int sortOrder = 0});

  /// Menghapus kategori (deleted_at). Produk di dalamnya tetap ada dan tampil di "Lainnya".
  Future<void> deleteCategory(String id);

  /// Membuat (id null) atau mengubah Produk (tanpa varian). Mengembalikan id.
  Future<String> saveProduct({
    required String tenantId,
    String? id,
    required String name,
    required int basePrice,
    String? categoryId,
    bool isActive = true,
  });

  Future<void> setProductActive(String id, bool isActive);

  /// Membuat (id null) atau mengubah varian. Mengembalikan id.
  Future<String> saveVariant({
    required String tenantId,
    required String productId,
    String? id,
    required String name,
    required int price,
    int sortOrder = 0,
  });

  /// Menghapus varian (deleted_at). Order lama yang memakainya tetap utuh.
  Future<void> deleteVariant(String id);
}

/// Pesan untuk layar; null = valid.
String? validateMenuName(String name) {
  final t = name.trim();
  if (t.isEmpty) return 'Nama wajib diisi.';
  if (t.length > 60) return 'Nama maksimal 60 huruf.';
  return null;
}

/// "25.000", "25000", "Rp25.000" → 25000. null bila kosong atau bukan angka rupiah utuh.
int? parseRupiahInput(String text) {
  final cleaned = text.trim().replaceAll(RegExp(r'^[Rr][Pp]\s*'), '').replaceAll('.', '');
  if (!RegExp(r'^\d{1,10}$').hasMatch(cleaned)) return null;
  return int.parse(cleaned);
}

/// Pesan untuk layar; null = valid.
String? validatePriceInput(String text) => parseRupiahInput(text) == null ? 'Isi harga dalam rupiah, mis. 25000.' : null;

int _byOrderThenName(int orderA, String nameA, int orderB, String nameB) {
  final s = orderA.compareTo(orderB);
  return s != 0 ? s : nameA.toLowerCase().compareTo(nameB.toLowerCase());
}

/// Menyusun [MenuCatalog] dari baris tabel (dipakai implementasi Supabase dan tes).
/// Baris dengan `deleted_at` terisi dibuang.
MenuCatalog catalogFromRows({
  required List<Map<String, dynamic>> categories,
  required List<Map<String, dynamic>> products,
  required List<Map<String, dynamic>> variants,
}) {
  bool alive(Map<String, dynamic> r) => r['deleted_at'] == null;
  int asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

  final variantsOf = <String, List<AdminVariant>>{};
  for (final v in variants.where(alive)) {
    final variant = AdminVariant(
      id: v['id'] as String,
      productId: v['product_id'] as String,
      name: v['name'] as String,
      price: asInt(v['price']),
      sortOrder: asInt(v['sort_order']),
    );
    variantsOf.putIfAbsent(variant.productId, () => []).add(variant);
  }
  for (final list in variantsOf.values) {
    list.sort((a, b) => _byOrderThenName(a.sortOrder, a.name, b.sortOrder, b.name));
  }

  return MenuCatalog(
    categories: [
      for (final c in categories.where(alive))
        AdminCategory(id: c['id'] as String, name: c['name'] as String, sortOrder: asInt(c['sort_order'])),
    ]..sort((a, b) => _byOrderThenName(a.sortOrder, a.name, b.sortOrder, b.name)),
    products: [
      for (final p in products.where(alive))
        AdminProduct(
          id: p['id'] as String,
          name: p['name'] as String,
          basePrice: asInt(p['base_price']),
          categoryId: p['category_id'] as String?,
          isActive: p['is_active'] != false && p['is_active'] != 0,
          variants: List.unmodifiable(variantsOf[p['id']] ?? const <AdminVariant>[]),
        ),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
  );
}

/// Kode galat PostgREST/Postgres → alasan. 42501 = ditolak RLS / tanpa hak.
MenuAdminFailureReason reasonForPostgrestCode(String? code) => switch (code) {
      '42501' || 'PGRST301' || '401' || '403' => MenuAdminFailureReason.forbidden,
      _ => MenuAdminFailureReason.unknown,
    };

class SupabaseMenuAdminRepository implements MenuAdminRepository {
  SupabaseMenuAdminRepository(this._client, {String Function()? newId}) : _newId = newId ?? newUuidV4;

  final SupabaseClient _client;
  final String Function() _newId;

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on MenuAdminFailure {
      rethrow;
    } on PostgrestException catch (e) {
      throw MenuAdminFailure(reasonForPostgrestCode(e.code));
    } catch (_) {
      throw const MenuAdminFailure(MenuAdminFailureReason.network);
    }
  }

  /// UPDATE yang tidak mengenai satu baris pun = baris tidak terlihat atau RLS menolak.
  Future<void> _update(String table, String id, Map<String, Object?> values) async {
    final rows = await _client.from(table).update(values).eq('id', id).select('id');
    if (rows.isEmpty) throw const MenuAdminFailure(MenuAdminFailureReason.forbidden);
  }

  String get _now => DateTime.now().toUtc().toIso8601String();

  @override
  Future<MenuCatalog> load(String tenantId) => _guard(() async {
        final categories = await _client
            .from('categories')
            .select('id, name, sort_order, deleted_at')
            .eq('tenant_id', tenantId)
            .isFilter('deleted_at', null);
        final products = await _client
            .from('products')
            .select('id, category_id, name, base_price, is_active, deleted_at')
            .eq('tenant_id', tenantId)
            .isFilter('deleted_at', null);
        final variants = await _client
            .from('product_variants')
            .select('id, product_id, name, price, sort_order, deleted_at')
            .eq('tenant_id', tenantId)
            .isFilter('deleted_at', null);
        return catalogFromRows(categories: categories, products: products, variants: variants);
      });

  @override
  Future<String> saveCategory({required String tenantId, String? id, required String name, int sortOrder = 0}) =>
      _guard(() async {
        final values = {'name': name.trim(), 'sort_order': sortOrder};
        if (id != null) {
          await _update('categories', id, values);
          return id;
        }
        final newId = _newId();
        await _client.from('categories').insert({'id': newId, 'tenant_id': tenantId, ...values});
        return newId;
      });

  @override
  Future<void> deleteCategory(String id) => _guard(() => _update('categories', id, {'deleted_at': _now}));

  @override
  Future<String> saveProduct({
    required String tenantId,
    String? id,
    required String name,
    required int basePrice,
    String? categoryId,
    bool isActive = true,
  }) =>
      _guard(() async {
        final values = {
          'name': name.trim(),
          'base_price': basePrice,
          'category_id': categoryId,
          'is_active': isActive,
        };
        if (id != null) {
          await _update('products', id, values);
          return id;
        }
        final newId = _newId();
        await _client.from('products').insert({'id': newId, 'tenant_id': tenantId, ...values});
        return newId;
      });

  @override
  Future<void> setProductActive(String id, bool isActive) =>
      _guard(() => _update('products', id, {'is_active': isActive}));

  @override
  Future<String> saveVariant({
    required String tenantId,
    required String productId,
    String? id,
    required String name,
    required int price,
    int sortOrder = 0,
  }) =>
      _guard(() async {
        final values = {'name': name.trim(), 'price': price, 'sort_order': sortOrder};
        if (id != null) {
          await _update('product_variants', id, values);
          return id;
        }
        final newId = _newId();
        await _client
            .from('product_variants')
            .insert({'id': newId, 'tenant_id': tenantId, 'product_id': productId, ...values});
        return newId;
      });

  @override
  Future<void> deleteVariant(String id) => _guard(() => _update('product_variants', id, {'deleted_at': _now}));
}

/// Untuk tes / mode demo. [failWith] membuat setiap penulisan gagal; [failLoad] membuat muat gagal.
class InMemoryMenuAdminRepository implements MenuAdminRepository {
  InMemoryMenuAdminRepository({
    List<AdminCategory> categories = const [],
    List<AdminProduct> products = const [],
    this.failWith,
    this.failLoad = false,
  }) {
    for (final c in categories) {
      _categories[c.id] = c;
    }
    for (final p in products) {
      _products[p.id] = AdminProduct(
          id: p.id, name: p.name, basePrice: p.basePrice, categoryId: p.categoryId, isActive: p.isActive);
      for (final v in p.variants) {
        _variants[v.id] = v;
      }
    }
  }

  MenuAdminFailureReason? failWith;
  bool failLoad;
  var _seq = 0;
  final _categories = <String, AdminCategory>{};
  final _products = <String, AdminProduct>{};
  final _variants = <String, AdminVariant>{};

  /// Id yang dihapus (untuk tes).
  final deleted = <String>{};

  String _id(String prefix) => '$prefix-baru-${++_seq}';

  void _check() {
    final f = failWith;
    if (f != null) throw MenuAdminFailure(f);
  }

  @override
  Future<MenuCatalog> load(String tenantId) async {
    if (failLoad) throw const MenuAdminFailure(MenuAdminFailureReason.network);
    return catalogFromRows(
      categories: [
        for (final c in _categories.values)
          {'id': c.id, 'name': c.name, 'sort_order': c.sortOrder, 'deleted_at': null},
      ],
      products: [
        for (final p in _products.values)
          {
            'id': p.id,
            'name': p.name,
            'base_price': p.basePrice,
            'category_id': p.categoryId,
            'is_active': p.isActive,
            'deleted_at': null,
          },
      ],
      variants: [
        for (final v in _variants.values)
          {
            'id': v.id,
            'product_id': v.productId,
            'name': v.name,
            'price': v.price,
            'sort_order': v.sortOrder,
            'deleted_at': null,
          },
      ],
    );
  }

  @override
  Future<String> saveCategory({required String tenantId, String? id, required String name, int sortOrder = 0}) async {
    _check();
    final key = id ?? _id('c');
    _categories[key] = AdminCategory(id: key, name: name.trim(), sortOrder: sortOrder);
    return key;
  }

  @override
  Future<void> deleteCategory(String id) async {
    _check();
    _categories.remove(id);
    deleted.add(id);
  }

  @override
  Future<String> saveProduct({
    required String tenantId,
    String? id,
    required String name,
    required int basePrice,
    String? categoryId,
    bool isActive = true,
  }) async {
    _check();
    final key = id ?? _id('p');
    _products[key] =
        AdminProduct(id: key, name: name.trim(), basePrice: basePrice, categoryId: categoryId, isActive: isActive);
    return key;
  }

  @override
  Future<void> setProductActive(String id, bool isActive) async {
    _check();
    final p = _products[id]!;
    _products[id] =
        AdminProduct(id: p.id, name: p.name, basePrice: p.basePrice, categoryId: p.categoryId, isActive: isActive);
  }

  @override
  Future<String> saveVariant({
    required String tenantId,
    required String productId,
    String? id,
    required String name,
    required int price,
    int sortOrder = 0,
  }) async {
    _check();
    final key = id ?? _id('v');
    _variants[key] = AdminVariant(id: key, productId: productId, name: name.trim(), price: price, sortOrder: sortOrder);
    return key;
  }

  @override
  Future<void> deleteVariant(String id) async {
    _check();
    _variants.remove(id);
    deleted.add(id);
  }
}
