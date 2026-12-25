import 'package:flutter_bloc/flutter_bloc.dart';

import 'menu_admin_repository.dart';

enum MenuAdminStatus { loading, loaded, error }

class MenuAdminState {
  const MenuAdminState({required this.status, this.catalog = const MenuCatalog(categories: [], products: [])});

  final MenuAdminStatus status;
  final MenuCatalog catalog;

  AdminProduct? product(String id) {
    for (final p in catalog.products) {
      if (p.id == id) return p;
    }
    return null;
  }
}

/// Layar kelola menu satu tenant. Setiap simpan menulis ke server lalu memuat ulang daftar,
/// supaya layar selalu sama dengan isi server (yang juga dikirim ke tablet).
/// Method simpan melempar [MenuAdminFailure]; daftar tidak berubah bila gagal.
class MenuAdminCubit extends Cubit<MenuAdminState> {
  MenuAdminCubit({required MenuAdminRepository repository, required this.tenantId})
      : _repository = repository,
        super(const MenuAdminState(status: MenuAdminStatus.loading));

  final MenuAdminRepository _repository;
  final String tenantId;

  Future<void> load() async {
    emit(MenuAdminState(status: MenuAdminStatus.loading, catalog: state.catalog));
    try {
      emit(MenuAdminState(status: MenuAdminStatus.loaded, catalog: await _repository.load(tenantId)));
    } on MenuAdminFailure {
      emit(MenuAdminState(status: MenuAdminStatus.error, catalog: state.catalog));
    }
  }

  Future<void> _refresh() async {
    try {
      emit(MenuAdminState(status: MenuAdminStatus.loaded, catalog: await _repository.load(tenantId)));
    } on MenuAdminFailure {
      // Simpan sudah berhasil; daftar lama dibiarkan sampai dimuat ulang.
    }
  }

  Future<String> saveCategory({String? id, required String name}) async {
    final sortOrder = id == null
        ? state.catalog.categories.fold<int>(0, (m, c) => c.sortOrder > m ? c.sortOrder : m) + 1
        : state.catalog.categories.firstWhere((c) => c.id == id).sortOrder;
    final saved = await _repository.saveCategory(tenantId: tenantId, id: id, name: name, sortOrder: sortOrder);
    await _refresh();
    return saved;
  }

  Future<void> deleteCategory(String id) async {
    await _repository.deleteCategory(id);
    await _refresh();
  }

  Future<String> saveProduct({
    String? id,
    required String name,
    required int basePrice,
    String? categoryId,
    bool isActive = true,
  }) async {
    final saved = await _repository.saveProduct(
      tenantId: tenantId,
      id: id,
      name: name,
      basePrice: basePrice,
      categoryId: categoryId,
      isActive: isActive,
    );
    await _refresh();
    return saved;
  }

  Future<void> setProductActive(String id, bool isActive) async {
    await _repository.setProductActive(id, isActive);
    await _refresh();
  }

  Future<void> saveVariant({required String productId, String? id, required String name, required int price}) async {
    final existing = state.product(productId)?.variants ?? const <AdminVariant>[];
    final sortOrder = id == null
        ? existing.fold<int>(0, (m, v) => v.sortOrder > m ? v.sortOrder : m) + 1
        : existing.firstWhere((v) => v.id == id).sortOrder;
    await _repository.saveVariant(
      tenantId: tenantId,
      productId: productId,
      id: id,
      name: name,
      price: price,
      sortOrder: sortOrder,
    );
    await _refresh();
  }

  Future<void> deleteVariant(String id) async {
    await _repository.deleteVariant(id);
    await _refresh();
  }
}
