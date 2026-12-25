import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fnb_core/fnb_core.dart';
import 'package:material_ui/material_ui.dart';

import 'menu_admin_cubit.dart';
import 'menu_admin_repository.dart';

String menuAdminMessage(MenuAdminFailureReason r) => switch (r) {
      MenuAdminFailureReason.forbidden =>
        'Anda tidak berhak mengubah menu. Hanya owner (atau manager seluruh usaha) yang bisa.',
      MenuAdminFailureReason.network => 'Tidak bisa terhubung ke server. Periksa koneksi internet.',
      MenuAdminFailureReason.unknown => 'Perubahan gagal disimpan. Coba lagi.',
    };

/// Owner mengelola kategori, Produk, dan varian. Menu berlaku untuk semua Cabang tenant
/// dan sampai ke tablet kasir lewat sinkron. Butuh internet.
class MenuAdminPage extends StatelessWidget {
  const MenuAdminPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MenuAdminCubit>();
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola menu')),
      body: BlocBuilder<MenuAdminCubit, MenuAdminState>(
        builder: (context, state) {
          switch (state.status) {
            case MenuAdminStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case MenuAdminStatus.error:
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Menu gagal dimuat. Periksa koneksi internet.', key: Key('menu-admin-error')),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: cubit.load, child: const Text('Coba lagi')),
                ]),
              );
            case MenuAdminStatus.loaded:
              return _CatalogList(catalog: state.catalog);
          }
        },
      ),
    );
  }
}

class _CatalogList extends StatelessWidget {
  const _CatalogList({required this.catalog});

  final MenuCatalog catalog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = catalog.productsByCategory();
    final others = grouped[null] ?? const <AdminProduct>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Menu berlaku untuk semua Cabang. Perubahan sampai ke tablet kasir setelah tersinkron.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            key: const Key('add-product'),
            onPressed: () => openProductEditor(context),
            icon: const Icon(Icons.add),
            label: const Text('Tambah produk'),
          ),
          OutlinedButton.icon(
            key: const Key('add-category'),
            onPressed: () => _editCategory(context, null),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Tambah kategori'),
          ),
        ]),
        const SizedBox(height: 16),
        if (catalog.categories.isEmpty && catalog.products.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Belum ada menu. Mulai dengan menambah kategori, lalu produk.',
              key: Key('menu-empty'),
              textAlign: TextAlign.center,
            ),
          ),
        for (final category in catalog.categories) ...[
          Row(children: [
            Expanded(child: Text(category.name, style: theme.textTheme.titleMedium)),
            IconButton(
              key: Key('edit-category-${category.id}'),
              tooltip: 'Ubah nama ${category.name}',
              onPressed: () => _editCategory(context, category),
              icon: const Icon(Icons.edit_outlined),
            ),
            IconButton(
              key: Key('delete-category-${category.id}'),
              tooltip: 'Hapus ${category.name}',
              onPressed: () => _deleteCategory(context, category, grouped[category.id]?.length ?? 0),
              icon: const Icon(Icons.delete_outline),
            ),
          ]),
          _ProductCards(products: grouped[category.id] ?? const []),
          const SizedBox(height: 12),
        ],
        if (others.isNotEmpty) ...[
          Text('Lainnya (tanpa kategori)', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          _ProductCards(products: others),
        ],
      ],
    );
  }
}

class _ProductCards extends StatelessWidget {
  const _ProductCards({required this.products});

  final List<AdminProduct> products;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Belum ada produk.'));
    }
    final theme = Theme.of(context);
    return Column(
      children: [
        for (final p in products)
          Card(
            child: ListTile(
              key: Key('product-${p.id}'),
              title: Text(p.name),
              subtitle: Text(productSummary(p)),
              trailing: p.isActive
                  ? const Icon(Icons.chevron_right)
                  : Text('Nonaktif', style: TextStyle(color: theme.colorScheme.error)),
              onTap: () => openProductEditor(context, productId: p.id),
            ),
          ),
      ],
    );
  }
}

/// Mis. "Rp25.000" atau "2 varian: Regular Rp18.000, Large Rp22.000".
String productSummary(AdminProduct p) {
  if (p.variants.isEmpty) return formatRupiah(p.basePrice, symbol: true);
  final list = p.variants.map((v) => '${v.name} ${formatRupiah(v.price, symbol: true)}').join(', ');
  return '${p.variants.length} varian: $list';
}

void openProductEditor(BuildContext context, {String? productId}) {
  final cubit = context.read<MenuAdminCubit>();
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => BlocProvider.value(value: cubit, child: ProductEditorPage(productId: productId)),
  ));
}

Future<void> _editCategory(BuildContext context, AdminCategory? category) async {
  final cubit = context.read<MenuAdminCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => EditFieldsDialog(
      title: category == null ? 'Kategori baru' : 'Ubah kategori',
      fields: [FieldSpec(key: 'category-name', label: 'Nama kategori', initial: category?.name ?? '')],
      validate: (v) => validateMenuName(v[0]),
      onSave: (v) => cubit.saveCategory(id: category?.id, name: v[0]),
    ),
  );
  if (saved == true) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Kategori tersimpan.')));
  }
}

Future<void> _deleteCategory(BuildContext context, AdminCategory category, int productCount) async {
  final cubit = context.read<MenuAdminCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final ok = await confirmDelete(
    context,
    title: 'Hapus kategori ${category.name}?',
    body: productCount == 0
        ? 'Kategori ini kosong.'
        : '$productCount produk di dalamnya tidak ikut terhapus dan akan tampil di "Lainnya".',
  );
  if (!ok) return;
  try {
    await cubit.deleteCategory(category.id);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Kategori ${category.name} dihapus.')));
  } on MenuAdminFailure catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(menuAdminMessage(e.reason))));
  }
}

Future<bool> confirmDelete(BuildContext context, {required String title, required String body}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
        FilledButton(
          key: const Key('confirm-delete'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Ubah satu Produk: nama, harga dasar, kategori, tampil di kasir, dan variannya.
/// [productId] null = Produk baru; varian bisa ditambah setelah Produk disimpan.
class ProductEditorPage extends StatefulWidget {
  const ProductEditorPage({super.key, this.productId});

  final String? productId;

  @override
  State<ProductEditorPage> createState() => _ProductEditorPageState();
}

class _ProductEditorPageState extends State<ProductEditorPage> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  String? _productId;
  String? _categoryId;
  bool _active = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _productId = widget.productId;
    final cubit = context.read<MenuAdminCubit>();
    final p = _productId == null ? null : cubit.state.product(_productId!);
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(text: p == null ? '' : '${p.basePrice}');
    final categories = cubit.state.catalog.categories;
    _categoryId = p != null
        ? (categories.any((c) => c.id == p.categoryId) ? p.categoryId : null)
        : (categories.isEmpty ? null : categories.first.id);
    _active = p?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final invalid = validateMenuName(_name.text) ?? validatePriceInput(_price.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final isNew = _productId == null;
    try {
      final id = await context.read<MenuAdminCubit>().saveProduct(
            id: _productId,
            name: _name.text,
            basePrice: parseRupiahInput(_price.text)!,
            categoryId: _categoryId,
            isActive: _active,
          );
      if (!mounted) return;
      setState(() {
        _productId = id;
        _saving = false;
      });
      messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(isNew ? 'Produk tersimpan. Tambahkan varian bila perlu.' : 'Produk tersimpan.'),
      ));
    } on MenuAdminFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = menuAdminMessage(e.reason);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_productId == null ? 'Produk baru' : 'Ubah produk')),
      body: BlocBuilder<MenuAdminCubit, MenuAdminState>(
        builder: (context, state) {
          final product = _productId == null ? null : state.product(_productId!);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                key: const Key('product-name'),
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nama produk'),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('product-price'),
                controller: _price,
                decoration: const InputDecoration(
                  labelText: 'Harga dasar (Rp)',
                  helperText: 'Dipakai bila produk tidak punya varian dan Cabang tidak punya harga khusus.',
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              const SizedBox(height: 16),
              Text('Kategori', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in state.catalog.categories)
                  ChoiceChip(
                    key: Key('product-category-${c.id}'),
                    label: Text(c.name),
                    selected: _categoryId == c.id,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
                ChoiceChip(
                  key: const Key('product-category-none'),
                  label: const Text('Tanpa kategori'),
                  selected: _categoryId == null,
                  onSelected: (_) => setState(() => _categoryId = null),
                ),
              ]),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const Key('product-active'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampil di kasir'),
                subtitle: const Text('Matikan untuk menonaktifkan produk tanpa menghapus riwayat penjualannya.'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error!, key: const Key('product-error'), style: TextStyle(color: theme.colorScheme.error)),
                ),
              FilledButton(
                key: const Key('save-product'),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Simpan produk'),
              ),
              const Divider(height: 32),
              Text('Varian', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text('Harga varian menggantikan harga dasar. Bila ada varian, kasir wajib memilih satu.'),
              const SizedBox(height: 8),
              if (product == null)
                const Text('Simpan produk dulu untuk menambah varian.', key: Key('variants-after-save'))
              else ...[
                for (final v in product.variants)
                  Card(
                    child: ListTile(
                      key: Key('variant-${v.id}'),
                      title: Text(v.name),
                      subtitle: Text(formatRupiah(v.price, symbol: true)),
                      onTap: () => _editVariant(context, product, v),
                      trailing: IconButton(
                        key: Key('delete-variant-${v.id}'),
                        tooltip: 'Hapus ${v.name}',
                        onPressed: () => _deleteVariant(context, v),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('add-variant'),
                    onPressed: () => _editVariant(context, product, null),
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah varian'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _editVariant(BuildContext context, AdminProduct product, AdminVariant? variant) async {
    final cubit = context.read<MenuAdminCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => EditFieldsDialog(
        title: variant == null ? 'Varian baru untuk ${product.name}' : 'Ubah varian',
        fields: [
          FieldSpec(key: 'variant-name', label: 'Nama varian (mis. Regular, Large)', initial: variant?.name ?? ''),
          FieldSpec(key: 'variant-price', label: 'Harga (Rp)', initial: variant == null ? '' : '${variant.price}', isPrice: true),
        ],
        validate: (v) => validateMenuName(v[0]) ?? validatePriceInput(v[1]),
        onSave: (v) => cubit.saveVariant(
          productId: product.id,
          id: variant?.id,
          name: v[0],
          price: parseRupiahInput(v[1])!,
        ),
      ),
    );
    if (saved == true) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Varian tersimpan.')));
    }
  }

  Future<void> _deleteVariant(BuildContext context, AdminVariant variant) async {
    final cubit = context.read<MenuAdminCubit>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await confirmDelete(
      context,
      title: 'Hapus varian ${variant.name}?',
      body: 'Order yang sudah memakai varian ini tidak berubah.',
    );
    if (!ok) return;
    try {
      await cubit.deleteVariant(variant.id);
      messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Varian ${variant.name} dihapus.')));
    } on MenuAdminFailure catch (e) {
      messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(menuAdminMessage(e.reason))));
    }
  }
}

/// Satu kolom isian di [EditFieldsDialog].
class FieldSpec {
  const FieldSpec({required this.key, required this.label, this.initial = '', this.isPrice = false});

  final String key;
  final String label;
  final String initial;
  final bool isPrice;
}

/// Dialog isian sederhana: memeriksa dengan [validate], menyimpan dengan [onSave]
/// (boleh melempar [MenuAdminFailure]; pesannya tampil dan dialog tetap terbuka).
class EditFieldsDialog extends StatefulWidget {
  const EditFieldsDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.validate,
    required this.onSave,
  });

  final String title;
  final List<FieldSpec> fields;
  final String? Function(List<String> values) validate;
  final Future<Object?> Function(List<String> values) onSave;

  @override
  State<EditFieldsDialog> createState() => _EditFieldsDialogState();
}

class _EditFieldsDialogState extends State<EditFieldsDialog> {
  late final List<TextEditingController> _controllers = [
    for (final f in widget.fields) TextEditingController(text: f.initial),
  ];
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final values = [for (final c in _controllers) c.text];
    final invalid = widget.validate(values);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(values);
      if (mounted) Navigator.of(context).pop(true);
    } on MenuAdminFailure catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = menuAdminMessage(e.reason);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, f) in widget.fields.indexed)
              TextField(
                key: Key(f.key),
                controller: _controllers[i],
                decoration: InputDecoration(labelText: f.label),
                autofocus: i == 0,
                keyboardType: f.isPrice ? TextInputType.number : TextInputType.text,
                inputFormatters: f.isPrice ? [FilteringTextInputFormatter.digitsOnly] : null,
                textCapitalization: f.isPrice ? TextCapitalization.none : TextCapitalization.words,
                onSubmitted: i == widget.fields.length - 1 ? (_) => _save() : null,
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, key: const Key('dialog-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('dialog-save'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
