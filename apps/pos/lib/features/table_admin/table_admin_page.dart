import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../menu_admin/menu_admin_repository.dart' show MenuAdminFailure, MenuAdminFailureReason;
import 'table_admin_cubit.dart';
import 'table_admin_repository.dart';

String tableAdminMessage(MenuAdminFailureReason r) => switch (r) {
      MenuAdminFailureReason.forbidden => 'Anda tidak berhak mengubah meja. Hanya owner atau manager Cabang ini.',
      MenuAdminFailureReason.network => 'Tidak bisa terhubung ke server. Periksa koneksi internet.',
      MenuAdminFailureReason.unknown => 'Perubahan gagal disimpan. Coba lagi.',
    };

/// Owner/manager mengatur denah meja satu Cabang: area (opsional) dan meja. Meja sampai ke tablet kasir
/// lewat sinkron dan dipakai untuk bill terbuka. Butuh internet.
class TableAdminPage extends StatelessWidget {
  const TableAdminPage({super.key, required this.outletName});

  final String outletName;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TableAdminCubit>();
    return Scaffold(
      appBar: AppBar(title: Text('Meja · $outletName')),
      body: BlocBuilder<TableAdminCubit, TableAdminState>(
        builder: (context, state) {
          switch (state.status) {
            case TableAdminStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case TableAdminStatus.error:
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Daftar meja gagal dimuat. Periksa koneksi internet.', key: Key('table-admin-error')),
                  const SizedBox(height: 12),
                  FilledButton(onPressed: cubit.load, child: const Text('Coba lagi')),
                ]),
              );
            case TableAdminStatus.loaded:
              return _LayoutList(layout: state.layout);
          }
        },
      ),
    );
  }
}

/// Menjalankan simpan dan menampilkan pesan gagal. true = berhasil.
Future<bool> _attempt(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on MenuAdminFailure catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(tableAdminMessage(e.reason))));
    return false;
  }
}

class _LayoutList extends StatelessWidget {
  const _LayoutList({required this.layout});

  final TableLayout layout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grouped = layout.tablesByArea();
    final loose = grouped[null] ?? const <AdminTable>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Meja dipakai kasir untuk menyimpan bill (pesan dulu, bayar belakangan). '
            'Perubahan sampai ke tablet kasir setelah tersinkron.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            key: const Key('add-tables'),
            onPressed: () => _addTables(context),
            icon: const Icon(Icons.library_add_outlined),
            label: const Text('Tambah beberapa meja'),
          ),
          OutlinedButton.icon(
            key: const Key('add-table'),
            onPressed: () => _editTable(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Tambah satu meja'),
          ),
          OutlinedButton.icon(
            key: const Key('add-area'),
            onPressed: () => _editArea(context, null),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('Tambah area'),
          ),
        ]),
        const SizedBox(height: 16),
        if (layout.tables.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text('Belum ada meja. Mulai dengan "Tambah beberapa meja", mis. Meja 1 sampai Meja 10.',
                key: Key('no-admin-tables')),
          ),
        for (final area in layout.areas) ...[
          ListTile(
            key: Key('area-${area.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(area.name, style: theme.textTheme.titleMedium),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                key: Key('edit-area-${area.id}'),
                tooltip: 'Ubah area',
                onPressed: () => _editArea(context, area),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                key: Key('delete-area-${area.id}'),
                tooltip: 'Hapus area',
                onPressed: () => _deleteArea(context, area),
                icon: const Icon(Icons.delete_outline),
              ),
            ]),
          ),
          ..._tableTiles(context, grouped[area.id] ?? const []),
          if ((grouped[area.id] ?? const []).isEmpty)
            const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Belum ada meja di area ini.')),
        ],
        if (loose.isNotEmpty) ...[
          if (layout.areas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('Tanpa area', style: theme.textTheme.titleMedium),
            ),
          ..._tableTiles(context, loose),
        ],
      ],
    );
  }

  List<Widget> _tableTiles(BuildContext context, List<AdminTable> tables) => [
        for (final t in tables)
          Card.outlined(
            child: ListTile(
              key: Key('admin-table-${t.id}'),
              leading: const Icon(Icons.table_restaurant_outlined),
              title: Text(t.name),
              subtitle: Text('${t.seats} kursi'),
              onTap: () => _editTable(context, t),
              trailing: IconButton(
                key: Key('delete-table-${t.id}'),
                tooltip: 'Hapus ${t.name}',
                onPressed: () => _deleteTable(context, t),
                icon: const Icon(Icons.delete_outline),
              ),
            ),
          ),
      ];
}

Future<bool> _confirm(BuildContext context, {required String title, required String body}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Batal')),
        FilledButton(
          key: const Key('confirm-delete'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<void> _deleteTable(BuildContext context, AdminTable table) async {
  final cubit = context.read<TableAdminCubit>();
  final ok = await _confirm(
    context,
    title: 'Hapus ${table.name}?',
    body: 'Meja hilang dari tablet kasir setelah tersinkron. Order lama di meja ini tetap tercatat.',
  );
  if (!ok || !context.mounted) return;
  await _attempt(context, () => cubit.deleteTable(table.id));
}

Future<void> _deleteArea(BuildContext context, AdminArea area) async {
  final cubit = context.read<TableAdminCubit>();
  final ok = await _confirm(
    context,
    title: 'Hapus area ${area.name}?',
    body: 'Meja di area ini tidak ikut terhapus; meja tampil di "Tanpa area".',
  );
  if (!ok || !context.mounted) return;
  await _attempt(context, () => cubit.deleteArea(area.id));
}

Future<void> _editArea(BuildContext context, AdminArea? area) async {
  final cubit = context.read<TableAdminCubit>();
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(
      title: area == null ? 'Tambah area' : 'Ubah area',
      label: 'Nama area',
      hint: 'Mis. Indoor, Teras',
      initial: area?.name ?? '',
      validate: (v) => validateTableName(v, taken: [for (final a in cubit.state.layout.areas) if (a.id != area?.id) a.name])
          ?.replaceAll('meja lain', 'area lain'),
    ),
  );
  if (name == null || !context.mounted) return;
  await _attempt(context, () => cubit.saveArea(id: area?.id, name: name));
}

Future<void> _editTable(BuildContext context, AdminTable? table) async {
  final cubit = context.read<TableAdminCubit>();
  final result = await showDialog<_TableInput>(
    context: context,
    builder: (_) => _TableDialog(
      table: table,
      areas: cubit.state.layout.areas,
      takenNames: cubit.tableNames(exceptId: table?.id),
    ),
  );
  if (result == null || !context.mounted) return;
  await _attempt(
    context,
    () => cubit.saveTable(id: table?.id, name: result.name, seats: result.seats, areaId: result.areaId),
  );
}

Future<void> _addTables(BuildContext context) async {
  final cubit = context.read<TableAdminCubit>();
  final messenger = ScaffoldMessenger.of(context);
  final result = await showDialog<_RangeInput>(
    context: context,
    builder: (_) => _RangeDialog(areas: cubit.state.layout.areas, existing: cubit.tableNames()),
  );
  if (result == null || !context.mounted) return;
  var added = 0;
  final ok = await _attempt(context, () async {
    added = await cubit.addTables(
      prefix: result.prefix,
      from: result.from,
      to: result.to,
      seats: result.seats,
      areaId: result.areaId,
    );
  });
  if (ok) messenger.showSnackBar(SnackBar(content: Text('$added meja ditambahkan.')));
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.initial,
    required this.validate,
    this.hint,
  });

  final String title;
  final String label;
  final String? hint;
  final String initial;
  final String? Function(String) validate;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final error = widget.validate(_text.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_text.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const Key('text-dialog-field'),
        controller: _text,
        autofocus: true,
        decoration: InputDecoration(labelText: widget.label, hintText: widget.hint, errorText: _error),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(key: const Key('text-dialog-save'), onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

typedef _TableInput = ({String name, int seats, String? areaId});

/// Pilihan area di dialog; null = tanpa area.
Widget _areaPicker({required List<AdminArea> areas, required String? value, required ValueChanged<String?> onChanged}) =>
    Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Area'),
        const SizedBox(height: 4),
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(
            key: const Key('table-area-none'),
            label: const Text('Tanpa area'),
            selected: value == null,
            onSelected: (_) => onChanged(null),
          ),
          for (final a in areas)
            ChoiceChip(
              key: Key('table-area-${a.id}'),
              label: Text(a.name),
              selected: value == a.id,
              onSelected: (_) => onChanged(a.id),
            ),
        ]),
      ]),
    );

class _TableDialog extends StatefulWidget {
  const _TableDialog({required this.table, required this.areas, required this.takenNames});

  final AdminTable? table;
  final List<AdminArea> areas;
  final List<String> takenNames;

  @override
  State<_TableDialog> createState() => _TableDialogState();
}

class _TableDialogState extends State<_TableDialog> {
  late final _name = TextEditingController(text: widget.table?.name ?? '');
  late final _seats = TextEditingController(text: '${widget.table?.seats ?? 4}');
  late String? _areaId = widget.areas.any((a) => a.id == widget.table?.areaId) ? widget.table?.areaId : null;
  String? _nameError;
  String? _seatsError;

  @override
  void dispose() {
    _name.dispose();
    _seats.dispose();
    super.dispose();
  }

  void _submit() {
    final nameError = validateTableName(_name.text, taken: widget.takenNames);
    final seatsError = validateSeats(_seats.text);
    if (nameError != null || seatsError != null) {
      setState(() {
        _nameError = nameError;
        _seatsError = seatsError;
      });
      return;
    }
    Navigator.of(context).pop((name: _name.text.trim(), seats: int.parse(_seats.text.trim()), areaId: _areaId));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.table == null ? 'Tambah meja' : 'Ubah meja'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const Key('table-name'),
            controller: _name,
            autofocus: true,
            decoration: InputDecoration(labelText: 'Nama meja', hintText: 'Mis. Meja 5', errorText: _nameError),
          ),
          TextField(
            key: const Key('table-seats'),
            controller: _seats,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            decoration: InputDecoration(labelText: 'Jumlah kursi', errorText: _seatsError),
          ),
          if (widget.areas.isNotEmpty)
            _areaPicker(areas: widget.areas, value: _areaId, onChanged: (v) => setState(() => _areaId = v)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(key: const Key('table-save'), onPressed: _submit, child: const Text('Simpan')),
      ],
    );
  }
}

typedef _RangeInput = ({String prefix, int from, int to, int seats, String? areaId});

class _RangeDialog extends StatefulWidget {
  const _RangeDialog({required this.areas, required this.existing});

  final List<AdminArea> areas;
  final List<String> existing;

  @override
  State<_RangeDialog> createState() => _RangeDialogState();
}

class _RangeDialogState extends State<_RangeDialog> {
  final _prefix = TextEditingController(text: 'Meja');
  final _from = TextEditingController(text: '1');
  final _to = TextEditingController(text: '10');
  final _seats = TextEditingController(text: '4');
  String? _areaId;

  @override
  void dispose() {
    _prefix.dispose();
    _from.dispose();
    _to.dispose();
    _seats.dispose();
    super.dispose();
  }

  List<String> get _names => tableNamesInRange(
        prefix: _prefix.text,
        from: int.tryParse(_from.text) ?? -1,
        to: int.tryParse(_to.text) ?? -1,
        existing: widget.existing,
      );

  @override
  Widget build(BuildContext context) {
    final names = _names;
    final seatsError = validateSeats(_seats.text);
    final from = int.tryParse(_from.text);
    final to = int.tryParse(_to.text);
    final rangeOk = from != null && to != null && to >= from && to - from < 50;
    final ready = names.isNotEmpty && seatsError == null && _prefix.text.trim().length <= 20;
    Widget number(String key, String label, TextEditingController c) => Expanded(
          child: TextField(
            key: Key(key),
            controller: c,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => setState(() {}),
          ),
        );
    return AlertDialog(
      title: const Text('Tambah beberapa meja'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            key: const Key('range-prefix'),
            controller: _prefix,
            decoration: const InputDecoration(labelText: 'Awalan nama', hintText: 'Mis. Meja'),
            onChanged: (_) => setState(() {}),
          ),
          Row(children: [
            number('range-from', 'Dari nomor', _from),
            const SizedBox(width: 12),
            number('range-to', 'Sampai nomor', _to),
          ]),
          TextField(
            key: const Key('range-seats'),
            controller: _seats,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(2)],
            decoration: InputDecoration(labelText: 'Kursi per meja', errorText: seatsError),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.areas.isNotEmpty)
            _areaPicker(areas: widget.areas, value: _areaId, onChanged: (v) => setState(() => _areaId = v)),
          const SizedBox(height: 12),
          Text(
            !rangeOk
                ? 'Isi rentang nomor, paling banyak 50 meja sekaligus.'
                : names.isEmpty
                    ? 'Semua nama di rentang ini sudah ada.'
                    : 'Akan ditambahkan ${names.length} meja: ${names.first}${names.length > 1 ? ' sampai ${names.last}' : ''}.',
            key: const Key('range-preview'),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        FilledButton(
          key: const Key('range-save'),
          onPressed: ready
              ? () => Navigator.of(context).pop((
                    prefix: _prefix.text.trim(),
                    from: int.parse(_from.text),
                    to: int.parse(_to.text),
                    seats: int.parse(_seats.text),
                    areaId: _areaId,
                  ))
              : null,
          child: const Text('Tambah'),
        ),
      ],
    );
  }
}
