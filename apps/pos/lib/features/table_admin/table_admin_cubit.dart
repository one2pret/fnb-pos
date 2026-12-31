import 'package:flutter_bloc/flutter_bloc.dart';

import '../menu_admin/menu_admin_repository.dart' show MenuAdminFailure;
import 'table_admin_repository.dart';

enum TableAdminStatus { loading, loaded, error }

class TableAdminState {
  const TableAdminState({required this.status, this.layout = const TableLayout(areas: [], tables: [])});

  final TableAdminStatus status;
  final TableLayout layout;
}

/// Layar kelola meja satu Cabang. Setiap simpan menulis ke server lalu memuat ulang denah.
/// Method simpan melempar [MenuAdminFailure]; denah tidak berubah bila gagal.
class TableAdminCubit extends Cubit<TableAdminState> {
  TableAdminCubit({required TableAdminRepository repository, required this.tenantId, required this.outletId})
      : _repository = repository,
        super(const TableAdminState(status: TableAdminStatus.loading));

  final TableAdminRepository _repository;
  final String tenantId;
  final String outletId;

  Future<void> load() async {
    emit(TableAdminState(status: TableAdminStatus.loading, layout: state.layout));
    try {
      emit(TableAdminState(status: TableAdminStatus.loaded, layout: await _repository.load(outletId)));
    } on MenuAdminFailure {
      emit(TableAdminState(status: TableAdminStatus.error, layout: state.layout));
    }
  }

  Future<void> _refresh() async {
    try {
      emit(TableAdminState(status: TableAdminStatus.loaded, layout: await _repository.load(outletId)));
    } on MenuAdminFailure {
      // Simpan sudah berhasil; denah lama dibiarkan sampai dimuat ulang.
    }
  }

  /// Nama meja yang sudah dipakai, kecuali meja [exceptId] (untuk validasi ubah nama).
  List<String> tableNames({String? exceptId}) => [
        for (final t in state.layout.tables)
          if (t.id != exceptId) t.name,
      ];

  Future<void> saveArea({String? id, required String name}) async {
    final areas = state.layout.areas;
    final sortOrder = id == null
        ? areas.fold<int>(0, (m, a) => a.sortOrder > m ? a.sortOrder : m) + 1
        : areas.firstWhere((a) => a.id == id).sortOrder;
    await _repository.saveArea(tenantId: tenantId, outletId: outletId, id: id, name: name, sortOrder: sortOrder);
    await _refresh();
  }

  Future<void> deleteArea(String id) async {
    await _repository.deleteArea(id);
    await _refresh();
  }

  Future<void> saveTable({String? id, required String name, required int seats, String? areaId}) async {
    final sortOrder = id == null ? 0 : state.layout.tables.firstWhere((t) => t.id == id).sortOrder;
    await _repository.saveTable(
      tenantId: tenantId,
      outletId: outletId,
      id: id,
      name: name,
      seats: seats,
      areaId: areaId,
      sortOrder: sortOrder,
    );
    await _refresh();
  }

  /// Menambah meja `prefix from` sampai `prefix to`; nama yang sudah ada dilewati.
  /// Mengembalikan jumlah meja yang ditambahkan.
  Future<int> addTables({
    required String prefix,
    required int from,
    required int to,
    required int seats,
    String? areaId,
  }) async {
    final names = tableNamesInRange(prefix: prefix, from: from, to: to, existing: tableNames());
    if (names.isEmpty) return 0;
    await _repository.addTables(tenantId: tenantId, outletId: outletId, names: names, seats: seats, areaId: areaId);
    await _refresh();
    return names.length;
  }

  Future<void> deleteTable(String id) async {
    await _repository.deleteTable(id);
    await _refresh();
  }
}
