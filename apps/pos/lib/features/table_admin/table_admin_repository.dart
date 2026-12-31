import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/uuid.dart';
import '../menu_admin/menu_admin_repository.dart' show MenuAdminFailure, MenuAdminFailureReason, reasonForPostgrestCode;
import '../open_bill/open_bill.dart' show compareNatural;

/// Area meja di satu Cabang (tabel `table_areas`), mis. "Indoor", "Teras".
class AdminArea {
  const AdminArea({required this.id, required this.name, this.sortOrder = 0});

  final String id;
  final String name;
  final int sortOrder;
}

/// Meja di satu Cabang (tabel `dining_tables`).
class AdminTable {
  const AdminTable({required this.id, required this.name, this.seats = 4, this.areaId, this.sortOrder = 0});

  final String id;
  final String name;
  final int seats;

  /// null = tanpa area (atau areanya sudah dihapus).
  final String? areaId;
  final int sortOrder;
}

/// Denah meja satu Cabang untuk layar kelola meja.
class TableLayout {
  const TableLayout({required this.areas, required this.tables});

  /// Urut `sort_order` lalu nama.
  final List<AdminArea> areas;

  /// Urut nama dengan angka alami ("Meja 2" sebelum "Meja 10").
  final List<AdminTable> tables;

  /// Meja per area; meja tanpa area atau yang areanya dihapus ada di kunci null.
  Map<String?, List<AdminTable>> tablesByArea() {
    final known = {for (final a in areas) a.id};
    final grouped = <String?, List<AdminTable>>{};
    for (final t in tables) {
      grouped.putIfAbsent(known.contains(t.areaId) ? t.areaId : null, () => []).add(t);
    }
    return grouped;
  }
}

/// Pesan untuk layar; null = valid.
String? validateTableName(String name, {Iterable<String> taken = const []}) {
  final t = name.trim();
  if (t.isEmpty) return 'Nama wajib diisi.';
  if (t.length > 30) return 'Nama maksimal 30 huruf.';
  if (taken.any((n) => n.trim().toLowerCase() == t.toLowerCase())) return 'Nama ini sudah dipakai meja lain.';
  return null;
}

/// Pesan untuk layar; null = valid. Jumlah kursi 1–99.
String? validateSeats(String text) {
  final n = int.tryParse(text.trim());
  if (n == null || n < 1 || n > 99) return 'Isi jumlah kursi 1 sampai 99.';
  return null;
}

/// Nama untuk "tambah beberapa meja": `prefix from` sampai `prefix to`, tanpa nama yang sudah ada.
/// Kosong bila rentang tidak sah (to < from, atau lebih dari 50 meja sekaligus).
List<String> tableNamesInRange({
  required String prefix,
  required int from,
  required int to,
  Iterable<String> existing = const [],
}) {
  if (from < 0 || to < from || to - from >= 50) return const [];
  final taken = {for (final n in existing) n.trim().toLowerCase()};
  final p = prefix.trim();
  return [
    for (var i = from; i <= to; i++)
      if (!taken.contains((p.isEmpty ? '$i' : '$p $i').toLowerCase())) p.isEmpty ? '$i' : '$p $i',
  ];
}

/// Kelola denah meja oleh owner/manager (butuh internet). Perubahan sampai ke tablet lewat sinkron
/// (stream `outlet_data` di powersync/sync-config.yaml). Hak tulis dijaga RLS (owner/manager Cabang).
/// Meja dan area tidak pernah dihapus permanen (deleted_at), karena Order lama merujuk mejanya.
///
/// Semua method melempar [MenuAdminFailure].
abstract interface class TableAdminRepository {
  Future<TableLayout> load(String outletId);

  /// Membuat (id null) atau mengubah area. Mengembalikan id.
  Future<String> saveArea({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int sortOrder = 0,
  });

  /// Menghapus area (deleted_at). Meja di dalamnya tetap ada, tampil tanpa area.
  Future<void> deleteArea(String id);

  /// Membuat (id null) atau mengubah meja. Mengembalikan id.
  Future<String> saveTable({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int seats = 4,
    String? areaId,
    int sortOrder = 0,
  });

  /// Menambah beberapa meja sekaligus (mis. "Meja 1" sampai "Meja 10").
  Future<void> addTables({
    required String tenantId,
    required String outletId,
    required List<String> names,
    int seats = 4,
    String? areaId,
  });

  /// Menghapus meja (deleted_at). Order lama yang memakainya tetap utuh.
  Future<void> deleteTable(String id);
}

int _asInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

/// Menyusun [TableLayout] dari baris tabel (dipakai implementasi Supabase dan tes).
/// Baris dengan `deleted_at` terisi dibuang.
TableLayout layoutFromRows({required List<Map<String, dynamic>> areas, required List<Map<String, dynamic>> tables}) {
  bool alive(Map<String, dynamic> r) => r['deleted_at'] == null;
  return TableLayout(
    areas: [
      for (final a in areas.where(alive))
        AdminArea(id: a['id'] as String, name: a['name'] as String, sortOrder: _asInt(a['sort_order'])),
    ]..sort((a, b) {
        final s = a.sortOrder.compareTo(b.sortOrder);
        return s != 0 ? s : compareNatural(a.name, b.name);
      }),
    tables: [
      for (final t in tables.where(alive))
        AdminTable(
          id: t['id'] as String,
          name: t['name'] as String,
          seats: _asInt(t['seats'], 4),
          areaId: t['area_id'] as String?,
          sortOrder: _asInt(t['sort_order']),
        ),
    ]..sort((a, b) => compareNatural(a.name, b.name)),
  );
}

class SupabaseTableAdminRepository implements TableAdminRepository {
  SupabaseTableAdminRepository(this._client, {String Function()? newId}) : _newId = newId ?? newUuidV4;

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
  Future<TableLayout> load(String outletId) => _guard(() async {
        final areas = await _client
            .from('table_areas')
            .select('id, name, sort_order, deleted_at')
            .eq('outlet_id', outletId)
            .isFilter('deleted_at', null);
        final tables = await _client
            .from('dining_tables')
            .select('id, area_id, name, seats, sort_order, deleted_at')
            .eq('outlet_id', outletId)
            .isFilter('deleted_at', null);
        return layoutFromRows(areas: areas, tables: tables);
      });

  @override
  Future<String> saveArea({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int sortOrder = 0,
  }) =>
      _guard(() async {
        final values = {'name': name.trim(), 'sort_order': sortOrder};
        if (id != null) {
          await _update('table_areas', id, values);
          return id;
        }
        final newId = _newId();
        await _client.from('table_areas').insert({'id': newId, 'tenant_id': tenantId, 'outlet_id': outletId, ...values});
        return newId;
      });

  @override
  Future<void> deleteArea(String id) => _guard(() => _update('table_areas', id, {'deleted_at': _now}));

  @override
  Future<String> saveTable({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int seats = 4,
    String? areaId,
    int sortOrder = 0,
  }) =>
      _guard(() async {
        final values = {'name': name.trim(), 'seats': seats, 'area_id': areaId, 'sort_order': sortOrder};
        if (id != null) {
          await _update('dining_tables', id, values);
          return id;
        }
        final newId = _newId();
        await _client.from('dining_tables').insert({'id': newId, 'tenant_id': tenantId, 'outlet_id': outletId, ...values});
        return newId;
      });

  @override
  Future<void> addTables({
    required String tenantId,
    required String outletId,
    required List<String> names,
    int seats = 4,
    String? areaId,
  }) =>
      _guard(() async {
        if (names.isEmpty) return;
        await _client.from('dining_tables').insert([
          for (final n in names)
            {
              'id': _newId(),
              'tenant_id': tenantId,
              'outlet_id': outletId,
              'name': n.trim(),
              'seats': seats,
              'area_id': areaId,
            },
        ]);
      });

  @override
  Future<void> deleteTable(String id) => _guard(() => _update('dining_tables', id, {'deleted_at': _now}));
}

/// Untuk tes / mode demo. [failWith] membuat setiap penulisan gagal.
class InMemoryTableAdminRepository implements TableAdminRepository {
  InMemoryTableAdminRepository({List<AdminArea> areas = const [], List<AdminTable> tables = const [], this.failWith}) {
    for (final a in areas) {
      _areas[a.id] = a;
    }
    for (final t in tables) {
      _tables[t.id] = t;
    }
  }

  MenuAdminFailureReason? failWith;
  var _seq = 0;
  final _areas = <String, AdminArea>{};
  final _tables = <String, AdminTable>{};

  /// Id yang dihapus (untuk tes).
  final deleted = <String>{};

  void _check() {
    final f = failWith;
    if (f != null) throw MenuAdminFailure(f);
  }

  @override
  Future<TableLayout> load(String outletId) async => layoutFromRows(
        areas: [
          for (final a in _areas.values) {'id': a.id, 'name': a.name, 'sort_order': a.sortOrder, 'deleted_at': null},
        ],
        tables: [
          for (final t in _tables.values)
            {
              'id': t.id,
              'name': t.name,
              'seats': t.seats,
              'area_id': t.areaId,
              'sort_order': t.sortOrder,
              'deleted_at': null,
            },
        ],
      );

  @override
  Future<String> saveArea({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int sortOrder = 0,
  }) async {
    _check();
    final key = id ?? 'area-baru-${++_seq}';
    _areas[key] = AdminArea(id: key, name: name.trim(), sortOrder: sortOrder);
    return key;
  }

  @override
  Future<void> deleteArea(String id) async {
    _check();
    _areas.remove(id);
    deleted.add(id);
  }

  @override
  Future<String> saveTable({
    required String tenantId,
    required String outletId,
    String? id,
    required String name,
    int seats = 4,
    String? areaId,
    int sortOrder = 0,
  }) async {
    _check();
    final key = id ?? 'meja-baru-${++_seq}';
    _tables[key] = AdminTable(id: key, name: name.trim(), seats: seats, areaId: areaId, sortOrder: sortOrder);
    return key;
  }

  @override
  Future<void> addTables({
    required String tenantId,
    required String outletId,
    required List<String> names,
    int seats = 4,
    String? areaId,
  }) async {
    _check();
    for (final n in names) {
      final key = 'meja-baru-${++_seq}';
      _tables[key] = AdminTable(id: key, name: n.trim(), seats: seats, areaId: areaId);
    }
  }

  @override
  Future<void> deleteTable(String id) async {
    _check();
    _tables.remove(id);
    deleted.add(id);
  }
}
